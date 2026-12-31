-- KH2's command menu, client (HUD plan H2 task 12: our notes; spec
-- our notes G4 - G6, G11, project decision). Attack / Magic / Items /
-- Drive bottom left, the Drive page (instead of stage 1's picker), the Reaction slot in KH2's art above it.
-- Only while KH2Sora.CMenuActive() = KH2Sora.HudOn() (cl_hud.lua) AND the bake has the menu's parts (KH2Sora.Hud.ok2) AND
-- the Keyblade is out; else keys, pads, picker and Reaction box are exactly main's. Not in noclip / water / a vehicle
-- (KH2Sora.EngineMoves): still drawn, takes no input (KH2Sora.CMenuTakes()).
--
-- State: core/cmenu.lua (KH2Sora.CMenu = the state); routing: core/cmenuinput.lua. Presses come from
--   cl_input.lua    the pad / live pad (D-pad, the layout's confirm and cancel), +attack (= confirm: the selected row
--                   runs, Q4), +jump (= back while the page is open);
--   here            the mouse wheel (binds invprev / invnext, swallowed only while CMenuTakes) and the client commands
--                   kh2sora_cmenu_up / _down / _confirm / _back (unbound by default).
--   all through KH2Sora.CMenuPress(ev, src) -> core/cmenuinput.lua's out (plus the sound, the log and the pick).
--   A Drive page pick / Revert = KH2Sora.DriveMenuPick (cl_drive.lua): stage 1's checks, message and DMENU line.
--   KH2Sora.CMenuTakeAttack() -> true once: kh2sora_cmenu_confirm ran Attack; cl_input.lua puts it into the next command.
--   KH2Sora.CMenuDrive(src) -> bool: kh2sora_drive_menu (cl_drive.lua) while the menu is on: the Drive page opens / closes
--     (in a form: the cursor goes to Revert); false = the menu is off, stage 1's picker answers.
--   Boss override (plan 3 Task 5): KH2Sora.BossTop() (cl_bosshud.lua) -> his four ids and texts, or nil: the top rows are his
--     (core/cmenu.lua st.boss_top); a confirm sends KH2Sora.BossCmdPress(cmd, slot, src).
--   KH2Sora.CMenuRcUsed(): the Reaction key was used (cl_input.lua duelSend): the slot flashes (comw ag 4).
--   Items (items plan task 5, kh2sora_feature_items 1): the Items row opens its page (cl_items.lua KH2Sora.ItemRows), a pick = that slot's
--     item (KH2Sora.ItemPick; refused there = the error sound, the page stays open).
--   Magic (magic task 9, kh2sora_feature_magic 1): the Magic row opens its page (cl_magic.lua KH2Sora.MagicRows), a pick = the spell
--     itself, whatever the shortcuts are (KH2Sora.MagicPick; it is cast, or lost, by the shared mover). While L1 (or +kh2sora_shortcut) is
--     held KH2's shortcut page shows instead of the top page, with the buttons of the pad in use; in Limit Form it has the form's four commands.
--   The second page (KH2's; core/cmenu.lua m.second): D-pad Left turns to it and back. While it turns the title runs once (Params.cmenuTurn), nothing slides (EXE, FOOTAGE)
--   Limit (cl_trinmenu.lua, kh2sora_feature_trinity 1): its list, one row, Trinity; or KH2Sora.CMenuLimits(src) -> bool (kh2sora_limit). A pick = KH2Sora.TrinityChoose
--   Gestures (cl_gesture.lua, kh2sora_feature_gestures 1; ours): in Party's place on the second page, or KH2Sora.CMenuGestures(src) -> bool (kh2sora_gestures;
--     false = the menu is off). Its rows are KH2's own of the Items page under the menu's own title (GUESS, the look is ours). A pick = KH2Sora.GestureChoose; a grey row
--     says why in our box (KH2Sora.GestureTell)
--   Limit Form (limit task 11): the Magic row is "Limit", its page the four commands (KH2Sora.DriveMenuPick as the picker's rows);
--     Revert is the Drive row as in every form.
--   The skateboard (st.board, cl_board.lua): KH2's three commands of the ground, the air or a rail, each with its button (by what it does on foot, so the chosen layout counts);
--     no cursor. The menu takes no press: they go to the game as they are, only the wheel is kept (it would change his weapon). GUESS: the look is the one he chose; KH2's own
--     picture behind this menu was not read.
-- The page closes by itself (cursor on Attack) on: board, off (feature / Sora), dead, abil (the ability screen opened), weapon, hit (Loco's hurt modes), form, engine.
--
-- Draw (HUDPaint; KH2's 512 x 416 frame, side "left" of core/hudlayout.lua): every place / group id from the bake's
--   pieces.cmenu / rcslot (EXE COMMAND_DRAW, DATA comw; builder/hud/pieces.py), the Drive page's groups and the text
--   height from Params.cmenu*. KH2 stacks the pages: the Drive page draws whole over the top one, 16 units right.
--   A text starts at its piece + the anchor of the piece's running animation (DATA comw: top rows +4 at rest, Drive page -4,
--   Reaction slot +1; it slides with the piece) + label_dx (EXE).
--   Text colours by row state: KH2's (hud_kh2 via Kairi sora_hud.c COL_ST / SEL_ST); the font's pixels are 50% grey, so
--   a colour over 1.0 is drawn as further, additive passes (GMod clamps vertex colours; core/kh2text.lua passes).
--   No per-frame garbage (as cl_hud.lua): text polygons once per label / slot text, quads from core/hudseq.lua's memo.
-- Look (menu looks plan; core/menustyle.lua): ConVar kh2sora_cmd_style (client, saved, never sent), followed while the menu is
--   on (or its preview is open): KH2Sora.HudLook swaps the art behind the sequence "command"; page, cursor and slot stay.
--   KH2Sora.CMenuLook() -> drawn key, chosen key, why not. Always logged, once per change: "CMENU look <key>",
--   (kh2sora_debug_hud 1, a second later: "CMENU look cost <key> read=..ms longest frame=..ms lua=..MB"),
--   "CMENU look <key>: not in this build (<why>), Twilight Town drawn: run Setup again", "CMENU look <key>: unknown, ...".
-- Logs ("kh2sora: CMENU ..."; with kh2sora_debug_hud 1, the pick lines always): "move row=%s page=%s src=%s", "open drive
--   src=%s", "back src=%s", "attack src=%s", "pick %s ok=%d why=%s src=%s", "down owned=duel_invite
--   src=%s", "reset why=%s"; always: "drive menu refused src=%s why=noclip|vehicle|water|engine"; once,
--   always: "fallback: <why>" (the bake lacks the menu's parts: stage 1's picker stays).
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local CMenu = include("kh2sora/core/cmenu.lua")
local CMenuIn = include("kh2sora/core/cmenuinput.lua")
local KH2Text = include("kh2sora/core/kh2text.lua")
local Glyph = include("kh2sora/core/glyph.lua")
local Btn = include("kh2sora/core/buttons.lua")
local HudSeq = include("kh2sora/core/hudseq.lua")
local HudData = include("kh2sora/core/huddata.lua")
local MenuStyle = include("kh2sora/core/menustyle.lua")
local HudClip = include("kh2sora/core/hudclip.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
local Params = include("kh2sora/core/params.lua")
local Pack = include("kh2sora/core/loco_pack.lua")
local Board = include("kh2sora/core/board.lua")
local Limit = include("kh2sora/core/limit.lua")
assert(Board and HudData and MenuStyle and Limit and CMenu and CMenuIn and KH2Text and Glyph and Btn and HudSeq and HudClip and HudLayout and Params and Pack,
	"kh2sora: a command menu core file did not load")

local cvHud = GetConVar("kh2sora_feature_hud")
local cvDebug = GetConVar("kh2sora_debug_hud")
local cvDrive = GetConVar("kh2sora_feature_drive")
-- TEST ONLY (hud.live C9; default "" = no effect): the pad name the glyph pick sees
local cvPadName = CreateClientConVar("kh2sora_test_padname", "", false, false, "TEST ONLY: the controller name the button glyphs go by")

-- the look of the menu (menu looks plan; core/menustyle.lua's keys): this player's own choice, saved, never sent
local cvStyle = CreateClientConVar("kh2sora_cmd_style", MenuStyle.DEFAULT, true, false,
	"The look of KH2's command menu (only you see it; list: spawn menu > Utilities > GMODHearts): a key such as zz0 = Kingdom Hearts, tt0 = Twilight Town")

local HURT = { flinch = true, airflinch = true, blow = true, blowland = true } -- core/loco.lua HURT (as cl_reaction.lua)
local ROWS_AGE = 0.1 -- s, the menu re-reads the Drive rows' grey rules at least this often; a press always does
local NO_ROWS = {}

local m = CMenu.new()
KH2Sora.CMenu = m

local function dbg(fmt, ...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end

function KH2Sora.CMenuActive()
	if not KH2Sora.HudOn() or not KH2Sora.Hud.ok2 then return false end
	if KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then return false end -- HUD H4: the ability screen replaces it
	return KH2Sora.HasKeyblade(LocalPlayer())
end

local function riding(ply) -- "ground" | "air" | "rail" on the skateboard, else nil
	local mode = KH2Sora.BoardMode and IsValid(ply) and KH2Sora.BoardMode(ply) or nil
	return mode and Board.MOTION[mode].at or nil
end

function KH2Sora.CMenuTakes()
	return KH2Sora.CMenuActive() and not KH2Sora.EngineMoves(LocalPlayer()) and not riding(LocalPlayer())
end

local function formOf(ply) return ply.GetKS_form and ply:GetKS_form() or 0 end

-- core/cmenu.lua's st, refilled in place; fresh = re-read stage 1's rows now
local st = { form = 0, drive_on = false, drive_rows = NO_ROWS, slot_owns_down = false }
-- when the Drive rows were read, and for which gauge, form and end of the fight: a change of these shows at once. The rest they hang on (the forms'
-- settings and models, Anti's battle, a Limit's MP, ground and shots) by ROWS_AGE, on the top page too: "Drive" / "Limit" / Revert are dim by them
local rowsAt, rowsPts, rowsForm, rowsOver = -1, nil, nil, nil
local function gestPage() return m.page == "gestures" or m.page == "gestgroup" end
local function state(ply, fresh)
	st.form = formOf(ply)
	st.drive_on = cvDrive ~= nil and cvDrive:GetBool() and ply.GetDrivePts ~= nil
	st.over = KH2Sora.FightOver ~= nil and KH2Sora.FightOver(ply)
	local pts = st.drive_on and ply:GetDrivePts() or 0
	if not st.drive_on then
		st.drive_rows = NO_ROWS
	elseif fresh or pts ~= rowsPts or st.form ~= rowsForm or st.over ~= rowsOver or RealTime() - rowsAt >= ROWS_AGE or RealTime() < rowsAt then
		st.drive_rows, rowsAt, rowsPts, rowsForm, rowsOver = KH2Sora.DriveRows(), RealTime(), pts, st.form, st.over
	end
	st.limit = st.form == Limit.FORM and st.drive_on -- limit task 11
	st.limit_runs = st.limit and KH2Sora.LimitRuns ~= nil and KH2Sora.LimitRuns() ~= nil
	st.mp_charge = st.limit and ply:GetNW2Float("kh2sora_mpcharge", 0) > 0
	st.magic_rows, st.magic_charge, st.magic_form = nil, nil, nil
	if KH2Sora.MagicRows then st.magic_rows, st.magic_charge, st.magic_form = KH2Sora.MagicRows() end
	st.board = riding(ply)
	local two = fresh or m.second -- (the first page needs neither: not read on every picture)
	st.gest_rows = two and KH2Sora.GestureRows and KH2Sora.GestureRows(fresh) or nil
	st.trin_rows, st.trin_why = nil, nil
	if two and KH2Sora.TrinityRows then st.trin_rows, st.trin_why = KH2Sora.TrinityRows(fresh) end
	st.trin_stop = KH2Sora.TrinityStops ~= nil and KH2Sora.TrinityStops() -- cl_trinity.lua
	st.shortcut = KH2Sora.ShortcutHeld ~= nil and KH2Sora.ShortcutHeld()
	st.items_rows, st.items_why, st.items_dim = nil, nil, nil
	if KH2Sora.ItemRows then st.items_rows, st.items_why, st.items_dim = KH2Sora.ItemRows() end
	local e = KH2Sora.ReactionSlot and KH2Sora.ReactionSlot.top()
	st.slot_owns_down = e ~= nil and e.id == "duel_invite"
	st.boss_top, st.boss_names = nil, nil -- plan 3 Task 5: a boss's override of the four rows (cl_bosshud.lua)
	if KH2Sora.BossTop then st.boss_top, st.boss_names = KH2Sora.BossTop() end
	st.boss_attack = KH2Sora.BossAttack and KH2Sora.BossAttack() or nil -- or one of his commands in Attack's row
	return st
end

-- ---------------------------------------------------------------- presses
local pendAttack = false

local function ui(name)
	if name and KH2Sora.Sound and KH2Sora.Sound.play_ui then KH2Sora.Sound.play_ui(name) end
end

function KH2Sora.CMenuPress(ev, src)
	if KH2Sora.BossIntroPress then KH2Sora.BossIntroPress() end -- D-BOSS-32: also the wheel and the bound keys
	if KH2Sora.HudPress then KH2Sora.HudPress() end
	local out = CMenuIn.route(m, state(LocalPlayer(), true), ev)
	local a = out.action
	if a and a.kind == "bosscmd" then -- plan 3 Task 5: the server checks it (cl_bosshud.lua -> sv_boss.lua)
		if KH2Sora.BossCmdPress then KH2Sora.BossCmdPress(a.cmd, a.slot, src) end
	elseif a and (a.kind == "drive" or a.kind == "revert" or a.kind == "item" or a.kind == "magic" or a.kind == "limit" or a.kind == "gesture" or a.kind == "trinity" or a.kind == "trinstop") then
		local ok, why
		if a.kind == "item" then ok, why = KH2Sora.ItemPick(a.slot, src)
		elseif a.kind == "magic" then ok, why = KH2Sora.MagicPick(a.spell, src)
		elseif a.kind == "gesture" then ok, why = KH2Sora.GestureChoose(a.gesture, src)
		elseif a.kind == "trinity" then ok, why = KH2Sora.TrinityChoose(src)
		elseif a.kind == "trinstop" then ok = KH2Sora.TrinityStop()
		else ok, why = KH2Sora.DriveMenuPick(a.cmd or a.form or "revert") end
		if ok then CMenu.picked(m) else out.sound = "error" end
		KH2Sora.Log("CMENU pick %s ok=%d why=%s src=%s", a.id, ok and 1 or 0, ok and "-" or tostring(why), src)
	elseif out.log then
		if out.pick then KH2Sora.Log("%s src=%s", out.log, src) else dbg("%s src=%s", out.log, src) end
		if a and a.kind == "error" and (gestPage() or a.id == "gestures") and KH2Sora.GestureTell then KH2Sora.GestureTell(a.why) end
		if a and a.kind == "error" and (m.page == "limits" or a.id == "limits") and KH2Sora.TrinityTell then KH2Sora.TrinityTell(a.why) end
	end
	ui(out.sound)
	return out
end

function KH2Sora.CMenuTakeAttack()
	local p = pendAttack
	pendAttack = false
	return p
end

-- why the engine moves him (sh_move.lua engineMoves' rules)
local function engineWhy(ply)
	if riding(ply) then return "board" end
	if ply:InVehicle() then return "vehicle" end
	if ply:GetMoveType() == MOVETYPE_NOCLIP then return "noclip" end
	if ply:GetMoveType() == MOVETYPE_WALK and ply:WaterLevel() >= 2 then return "water" end
	return "engine"
end

local DRIVE_EV = { key_drive = true }
function KH2Sora.CMenuDrive(src)
	if not KH2Sora.CMenuActive() then return false end
	if KH2Sora.CMenuTakes() then
		KH2Sora.CMenuPress(DRIVE_EV, src)
	else
		KH2Sora.Log("CMENU drive menu refused src=%s why=%s", src, engineWhy(LocalPlayer()))
	end
	return true
end

local GEST_EV = { key_gest = true }
function KH2Sora.CMenuGestures(src)
	if not KH2Sora.CMenuActive() then return false end
	if KH2Sora.CMenuTakes() then
		KH2Sora.CMenuPress(GEST_EV, src)
	else
		local why = KH2Sora.GestureWhy and KH2Sora.GestureWhy() or engineWhy(LocalPlayer())
		KH2Sora.Log("CMENU gestures refused src=%s why=%s", src, why)
		if KH2Sora.GestureTell then KH2Sora.GestureTell(why) end
	end
	return true
end

local LIMIT_EV = { key_limit = true }
function KH2Sora.CMenuLimits(src)
	if not KH2Sora.CMenuActive() then return false end
	if KH2Sora.CMenuTakes() then
		KH2Sora.CMenuPress(LIMIT_EV, src)
	else
		local why = KH2Sora.TrinityWhy and KH2Sora.TrinityWhy() or engineWhy(LocalPlayer())
		KH2Sora.Log("CMENU limits refused src=%s why=%s", src, why)
		if KH2Sora.TrinityTell then KH2Sora.TrinityTell(why) end
	end
	return true
end

local function command(name, ev, help)
	concommand.Add("kh2sora_cmenu_" .. name, function()
		if KH2Sora.CMenuTakes() and KH2Sora.CMenuPress(ev, "cmd").attack then pendAttack = true end
	end, nil, help .. " (feature kh2sora_feature_hud 1, Keyblade out; unbound by default)")
end
command("up", { key_up = true }, "KH2 command menu: cursor up")
command("down", { key_down = true }, "KH2 command menu: cursor down")
command("confirm", { key_confirm = true }, "KH2 command menu: run the selected row")
command("back", { key_back = true }, "KH2 command menu: close the open page")

-- the mouse wheel (GUESS keys until it is tried): the cursor while the menu takes input, GMod's weapon switch otherwise
local WHEEL = { invprev = { wheel = 1 }, invnext = { wheel = -1 } }
hook.Add("PlayerBindPress", "kh2sora_cmenu", function(_, bind, pressed, code)
	if KH2Sora.PadBind and KH2Sora.PadBind(code) then return true end -- a pad button through Garry's Mod: cl_pad.lua reads it
	local ev = WHEEL[bind]
	if ev and pressed and KH2Sora.CMenuActive() and riding(LocalPlayer()) then return true end
	if not ev or not pressed or not KH2Sora.CMenuTakes() then return end
	KH2Sora.CMenuPress(ev, "wheel")
	return true
end)

-- ---------------------------------------------------------------- what closes the page
local lastForm = 0
local fallbackSaid = false

-- a hit closes the page once; he may open it again while the reaction plays (Drive goes from its GFR 8 on: D-DF-4)
local hurt = { on = false, seq = 0 }
local function hitNow(ply)
	local on = ply.GetMode ~= nil and HURT[Pack.mode_name(ply:GetMode()) or ""] == true
	local seq = ply.GetHitSeq and ply:GetHitSeq() or 0
	local new = on and (not hurt.on or seq ~= hurt.seq)
	return new, on, seq
end

local function closeWhy(ply)
	if not (cvHud and cvHud:GetBool()) or not IsValid(ply) or not KH2Sora.IsSora(ply) then return "off" end
	if not ply:Alive() then return "dead" end
	if KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then return "abil" end
	if not KH2Sora.CMenuActive() then return "weapon" end
	if KH2Sora.EngineMoves(ply) then return "engine" end
	if riding(ply) then return "board" end
	if hitNow(ply) then return "hit" end
	if formOf(ply) ~= lastForm then return "form" end
	return nil
end

-- the chosen look (header): loaded when the ConVar changes, tried once per change
local tried, lookWhy = MenuStyle.DEFAULT, nil
local cost = nil -- kh2sora_debug_hud 1: { key, ms of the read, when, longest frame since }
local restart = false -- the running groups start again in the new look (HUDPaint); page and cursor stay
local opens = nil -- how many pictures KH2's opening of the menu has had (opening, below) | nil: it is open
function KH2Sora.CMenuAnew() restart, opens = true, 0 end -- cl_hud.lua HudAnew
local function followLook()
	local key = string.lower(cvStyle:GetString())
	if key == "" then key = MenuStyle.DEFAULT end
	local lost = key ~= MenuStyle.DEFAULT and not lookWhy and not KH2Sora.Hud.look -- cl_hud.lua was refreshed alone
	if key == tried and not lost then return end
	tried, restart, opens = key, true, nil
	local t0 = SysTime()
	local ok, why = KH2Sora.HudLook(key)
	lookWhy = why
	if cvDebug and cvDebug:GetBool() then cost = { key, (SysTime() - t0) * 1000, RealTime(), 0 } end
	if ok then
		KH2Sora.Log("CMENU look %s", key)
	elseif why == "unknown" then
		KH2Sora.Log("CMENU look %s: unknown, Twilight Town drawn", key)
	else
		KH2Sora.Log("CMENU look %s: not in this build (%s), Twilight Town drawn: run Setup again", key, why)
	end
end

-- the key being drawn, the key last chosen, why that one is not drawn (nil = it is)
function KH2Sora.CMenuLook()
	local L = KH2Sora.Hud.look
	return L and L.key or MenuStyle.DEFAULT, tried, lookWhy
end

hook.Add("Think", "kh2sora_cmenu", function()
	if cost then
		if RealTime() > cost[3] then cost[4] = math.max(cost[4], FrameTime()) end
		if RealTime() - cost[3] > 1 then
			dbg("CMENU look cost %s read=%.1fms longest frame=%.1fms lua=%.1fMB", cost[1], cost[2], cost[4] * 1000, collectgarbage("count") / 1024)
			cost = nil
		end
	end
	if KH2Sora.CMenuActive() then followLook() end
	local ply = LocalPlayer()
	local Hud = KH2Sora.Hud
	if not fallbackSaid and cvHud and cvHud:GetBool() and Hud.ok and not Hud.ok2 then
		fallbackSaid = true
		KH2Sora.Log("CMENU fallback: %s", tostring(Hud.why2))
	end
	if m.page ~= "top" or m.second then
		local why = closeWhy(ply)
		if why then
			if CMenu.reset(m) then dbg("CMENU reset why=%s", why) end
			if why == "off" or why == "dead" then CMenu.first(m) end -- GUESS: KH2 starts again after a defeat
		elseif m.page ~= "top" and m.second and CMenu.tidy(m, state(ply, false)) then -- the host switched them off
			ui("cancel") -- EXE: sound 4
			dbg("CMENU reset why=empty")
		end
	end
	if IsValid(ply) then
		lastForm = formOf(ply)
		local _, on, seq = hitNow(ply)
		hurt.on, hurt.seq = on, seq
	end
end)

-- ---------------------------------------------------------------- text
local FONT_H = Params.cmenuFont.value
local BASE_UP = 0.583 -- the text cell's top above the row's middle / its height (Kairi sora_hud.c labels_flush, GUESS)
local RC_TEXT_DX, RC_TEXT_DX_LEFT = 10, -25 -- the Reaction text's start; -25 when the slot's group has text_x (EXE; DATA: lm0, the disc's al0)
local RC_SQUEEZE = 0.6 -- the narrowest letters (GUESS); the slot's room, per look and build: MenuStyle.rcWidth
local RC_GLYPH_DX = -21 -- the button cell's left edge from the text start (EXE, tt0command)
local RC_SUB_Y, RC_SUB_H = -41, 16 -- the decline hint's line, over the slot's frame (GUESS place / size)

local tcol = KH2Text.passes -- a KH2 text colour (0x80 = 1.0) as the passes that show it
-- KH2's text colours by row state (hud_kh2 via Kairi sora_hud.c COL_ST / SEL_ST)
local COL = { [0] = tcol(0xb4, 0xb4, 0xb4), [2] = tcol(0xb7, 0x79, 0), [5] = tcol(0x64, 0x64, 0x64) }
COL[1], COL[6] = COL[5], COL[5] -- 1 (nothing usable inside, as Items in the air): grey (FOOTAGE: 105 of 255, the white rows 186). GUESS: 6 (used up)
local SEL = { [0] = tcol(0xe6, 0xe6, 0xe6), [2] = tcol(0xff, 0xa7, 0), [5] = tcol(0x96, 0x96, 0x96) }
SEL[1], SEL[6] = SEL[5], SEL[5] -- 1: FOOTAGE (DC 275.3 s, the cursor on a dim "Drive"). GUESS: 6
local WHITE = { 1, 1, 1, 1 }
local RC_DIM = 0.6 -- a reaction command he cannot use now: its frame and button this dark, its name COL[5] (FOOTAGE: 73 / 123, 93 / 155, 107 / 182 of 255; name 91)
local SHADE = { RC_DIM, RC_DIM, RC_DIM, 1 }

-- one cell of a cell sheet (font / icons) as a polygon, its top left at (x, y), sx / sy units per PS2 px
local function cellPoly(sheetInfo, cell, x, y, sx, sy)
	local cw, ch = sheetInfo.cell[1], sheetInfo.cell[2]
	local u, v = (cell % sheetInfo.cols) * cw, math.floor(cell / sheetInfo.cols) * ch
	return HudClip.rect(x, y, x + cw * sx, y + ch * sy, u, v, u + cw, v + ch)
end

-- text -> { polys, missing = { { x, text, advance } } | nil, h }, origin = the text's left / its row's middle
local function buildText(text, h, max_w)
	local font = KH2Sora.Hud.data.font
	local k = h / font.cell[2]
	local l, sx
	if max_w then
		l, sx = KH2Text.fit(font, text, max_w / k, RC_SQUEEZE)
	else
		l, sx = KH2Text.layout(font, text), 1
	end
	local t = { h = h, w = l.w * k * sx }
	for _, g in ipairs(l.glyphs) do
		if not g.missing then
			t[#t + 1] = cellPoly(font, g.cell, g.x * k * sx, -BASE_UP * h, k * sx, k)
		elseif g.text then
			t.missing = t.missing or {}
			t.missing[#t.missing + 1] = { g.x * k * sx, g.text, KH2Text.MISSING * font.cell[1] * k * sx }
		end
	end
	return t
end

local fontPx = {} -- GMod fonts for the glyphs KH2's font lacks, per text height (GUESS look)
local function fallbackFont(h, unit)
	local name = "kh2sora_cmenu_" .. h
	local px = math.max(8, math.floor(h * unit * 0.8))
	if fontPx[name] ~= px then
		fontPx[name] = px
		surface.CreateFont(name, { font = "Verdana", size = px, weight = 700, extended = true })
	end
	return name
end

-- a line of KH2's letters anywhere on the screen, white: x = its middle, y = the top of its letters, px; h = their height in units, unit = px to one, shade = how far lower
-- right its shadow stands, units. false: this build has not KH2's letters
local lineTexts, WHITE_TEXT, SHADE_TEXT = {}, tcol(0xff, 0xff, 0xff), { { 0, 0, 0, 0.5 }, full = { 0, 0, 0 } }
local drawText
function KH2Sora.HudLine(text, h, x, y, unit, shade)
	local Hud = KH2Sora.Hud
	if not (Hud.ok2 and Hud.data and Hud.data.font and Hud.mats.font) then return false end
	local t = lineTexts[text]
	if not t or t.h ~= h or t.of ~= Hud.data then
		t = buildText(text, h)
		t.of, lineTexts[text] = Hud.data, t
	end
	local HD = KH2Sora.HudDraw
	local was = HD.ux
	HD.ux = unit
	x, y = x - t.w * unit / 2, y + BASE_UP * h * unit
	if shade then drawText(t, x + shade * unit, y + shade * unit, unit, SHADE_TEXT) end
	drawText(t, x, y, unit, WHITE_TEXT)
	HD.ux = was
	return true
end

local letterMat -- narrows a fallback letter to its advance (made once, at the first one)
local function glyphs(ox, oy, unit, t, c)
	local Hud, poly = KH2Sora.Hud, KH2Sora.HudDraw.poly
	local mat, sheet = Hud.mats.font, Hud.data.sheets.font
	local own = KH2Sora.HudDraw.batch(true) -- without meshes
	for pass = 1, #c do
		for i = 1, #t do poly(mat, sheet, t[i], ox, oy, unit, c[pass], pass == 1 and 0 or 1) end
	end
	if own then KH2Sora.HudDraw.batch(false) end
end
-- KH2 draws every word of the menu and of the Reaction slot over its own shadow: without it a grey word (a row he cannot use, the duel's "?") is hardly to be read
-- on the wood of its row (D-HUD-70; FOOTAGE, 11 words of two recordings fitted: 2.0 to 2.3 right, 1.0 to 1.4 down in HUD units, 0.53 to 0.61 of the light gone)
local SHADOW_DX, SHADOW_DY, SHADOW = 2, 1, { { 0, 0, 0, 0.56 }, full = { 0, 0, 0, 0.56 } }
function drawText(t, ox, oy, unit, c)
	if c ~= SHADOW and c ~= SHADE_TEXT and c ~= WHITE_TEXT then -- (HudLine's: a shade of its own)
		drawText(t, ox + SHADOW_DX * (KH2Sora.HudDraw.ux or unit), oy + SHADOW_DY * unit, unit, SHADOW)
	end
	KH2Sora.HudDraw.keep(t, c, 1, ox, oy, unit, glyphs) -- kept as meshes per text and colour: both tables stay
	if t.missing then
		local ux = KH2Sora.HudDraw.ux or unit
		surface.SetFont(fallbackFont(t.h, unit))
		local f = c.full
		surface.SetTextColor(255 * f[1], 255 * f[2], 255 * f[3], 255 * (f[4] or 1))
		for _, e in ipairs(t.missing) do
			local x, y = ox + e[1] * ux, oy - t.h * unit * 0.5
			local w, adv = surface.GetTextSize(e[2]), e[3] * ux
			if w > adv then -- squeezed name or a wide letter: it would lie over the next one (3-copy run HM9)
				letterMat = letterMat or Matrix()
				letterMat:SetField(1, 1, adv / w)
				letterMat:SetField(1, 4, x)
				letterMat:SetField(2, 4, y)
				cam.PushModelMatrix(letterMat, true)
				surface.SetTextPos(0, 0)
				surface.DrawText(e[2])
				cam.PopModelMatrix()
			else
				surface.SetTextPos(x, y)
				surface.DrawText(e[2])
			end
		end
	end
end

-- a row's label, once per row id: the bake's own text (cmd_<id> / form_<id>), else the id
local labels = {}
local function label(id)
	local t = labels[id]
	if not t then
		local L = KH2Sora.Hud.data.labels
		local l = L["cmd_" .. id] or L["form_" .. id]
		t = buildText(l and l.codes or (id:sub(1, 1):upper() .. id:sub(2)), FONT_H)
		labels[id] = t
	end
	return t
end

local texts = {} -- a text drawn as it is (an item's or a spell's name), once
local function textOf(s)
	local t = texts[s]
	if not t then
		t = buildText(s, FONT_H)
		texts[s] = t
	end
	return t
end

-- ---------------------------------------------------------------- sequences
-- Places and ids are the same in every look (EXE: constants, no style test), so one row: which look's art is
-- behind seq = KH2Sora.HudLook (cl_hud.lua): seq = the bake's sequence (its key names the sheet too), menu / rc = its key in the bake's
-- pieces, forms / items / magic / limit = the pages' groups, short = the shortcut page's. The rows' icon cells / groups are core/cmenu.lua's (Params.cmenuIcons).
local STYLES = {
	kh2 = { seq = "command", menu = "cmenu", rc = "rcslot", forms = Params.cmenuForms.value[1], items = Params.cmenuItems.value[1],
		magic = Params.cmenuMagic.value[1], limit = Params.cmenuLimit.value[1], short = Params.cmenuShort.value }, -- tt0command 'comw'
}
local style = STYLES.kh2
-- the gestures' pages (ours): the Items page's rows; title = the menu's own (paint), KH2 has none for them. GUESS: the look
local LIMITS = Params.cmenuLimits.value[1]
local GEST = { sel = Params.cmenuItems.value[1].sel, mid = Params.cmenuItems.value[1].mid, last = Params.cmenuItems.value[1].last }
local function limitName(id)
	local i = Limit.id_of(id)
	return i and Limit.CMDS[i].label or id
end
local q = {} -- the running groups: back title sel frame icon cursor psel ptitle rc flash

local function start(name, ag, once)
	local s = q[name]
	if not s then
		s = HudSeq.new(ag, once)
		q[name] = s
	end
	s.once = once or false
	HudSeq.restart(s, ag)
	return s
end

local ox, oy, unit, ux = 0, 0, 1, 1 -- ux = px per unit across (HudDraw.ux while this file draws)
local function group(name, x, y, dt)
	local s = q[name]
	HudSeq.advance(s, dt)
	local f = HudSeq.frame(KH2Sora.HudBake(style.seq), style.seq, s)
	return KH2Sora.HudDraw.run(style.seq, s.ag, f, s.t, ox + x * ux, oy + y * unit, unit, 1)
end
-- the plain rows (ag 11 / 16 / 75 / 76) on one clock: two equal frames, only lm0's are a 50-frame loop (DATA comw)
local rowClock = HudSeq.new(0)
local function plain(ag, x, y)
	rowClock.ag = ag
	local f = HudSeq.frame(KH2Sora.HudBake(style.seq), style.seq, rowClock)
	return KH2Sora.HudDraw.run(style.seq, ag, f, rowClock.t, ox + x * ux, oy + y * unit, unit, 1)
end

-- a text dx units right of its piece's anchor an (HudDraw.seq's; read only)
local function anchored(t, an, x, y, dx, c)
	drawText(t, ox + (x + (an and an.x or 0) + dx) * ux, oy + (y + (an and an.y or 0)) * unit, unit, c)
end

local shownCur, shownSub, shownPage, shownIcon, shownSecond, shownWide = nil, nil, nil, nil, false, nil
local TURN = { Params.cmenuTurn.value }

local COUNT_DX = 75 -- how many of a command are left ("x3", gold): KH2's units from the row's text to it. FOOTAGE (Xaldin, 720 lines: 130 px at 38 px a row of 22); GUESS: the colour not under the cursor
-- covered = how many bottom rows lie under the open page's: their words are left out (a few looks' rows are see-through)
local function topPage(P, rows, dt, covered)
	local n = #rows
	if m.second ~= shownSecond then -- the page turned: the title runs once, the selected row starts anew
		shownSecond, shownCur = m.second, nil
		if HudData.has(KH2Sora.HudBake(style.seq), style.seq, TURN) then start("title", TURN[1], true) end
	elseif q.title.once and q.title.done then start("title", P.ag_title) end
	if m.cur ~= shownCur or rows[m.cur].icon ~= shownIcon or rows[m.cur].wide ~= shownWide then
		shownCur, shownIcon, shownWide = m.cur, rows[m.cur].icon, rows[m.cur].wide
		start("sel", shownWide and LIMITS.sel or P.ag_row_sel); start("cursor", P.ag_cursor)
		if shownIcon then start("frame", P.ag_icon_frame); start("icon", shownIcon) end
	end
	group("back", P.x, P.y, dt)
	group("title", P.x, P.title_y0 - P.row_step * n, dt)
	for i = 1, n do
		local r = rows[i]
		local y = P.row_y0 - P.row_step * (n - i + 1)
		if i == m.cur then
			local x = P.x + P.sel_dx
			local an = group("sel", x, y, dt)
			if r.icon then -- (a boss's commands: neither icon nor cursor)
				group("frame", x, y, dt); group("icon", x, y, dt)
			end
			if (r.icon or r.cursor or r.id == "empty" or r.wide) and m.page == "top" then group("cursor", x, y, dt) end -- (an empty row: the cursor alone, EXE)
			if i <= n - covered then anchored(r.label and textOf(r.label) or label(r.id), an, x, y, P.label_dx, SEL[r.state]) end
		else
			local an = plain(r.wide and LIMITS.last or i == n and P.ag_row_last or P.ag_row, P.x, y) -- wide ("Stop"): as long as a row of its list (FOOTAGE; GUESS: which of KH2's long ones)
			if i <= n - covered then anchored(r.label and textOf(r.label) or label(r.id), an, P.x, y, P.label_dx, COL[r.state]) end
		end
		if r.count and i <= n - covered then
			local sel = i == m.cur
			anchored(textOf("x" .. r.count), nil, sel and P.x + P.sel_dx or P.x, y, P.label_dx + COUNT_DX, (sel and SEL or COL)[2])
		end
	end
end

-- a page over the top one, G = its groups; a row's text = its label, else names(id), else the bake's label of its id
local function subPage(P, G, rows, dt, names)
	local n = #rows
	local x0 = P.x + P.page_dx
	if G.title and shownPage ~= m.page then start("ptitle", G.title, true) end
	if shownPage ~= m.page or m.sub ~= shownSub then
		shownSub = m.sub
		start("psel", G.sel); start("cursor", P.ag_cursor)
	end
	if G.title then group("ptitle", x0, P.title_y0 - P.row_step * n, dt) end
	for i = 1, n do
		local r = rows[i]
		local y = P.row_y0 - P.row_step * (n - i + 1)
		local sel = i == math.min(m.sub, n)
		local x = x0 + (sel and P.sel_dx or 0)
		local an
		if sel then
			an = group("psel", x, y, dt)
			group("cursor", x, y, dt)
		else
			an = plain(i == n and G.last or G.mid, x, y)
		end
		anchored(r.label and textOf(r.label) or names and textOf(names(r.id)) or label(r.id), an, x, y, P.label_dx, (sel and SEL or COL)[r.state])
	end
end

-- KH2's shortcut page (magic task 9): no cursor; an empty slot has no text. Each row group has a second part for its button, 18 x 18 at
-- the anchor (DATA comw sg 38..41): on PC that place of the sheet is empty and the game puts the pad's own button there, as here (the
-- icon sheet's cell; the keyboard: the key's number).
local SC_ICON = 18
local scPolys, scKeys = {}, {}
local function device()
	local test = cvPadName:GetString()
	return Glyph.device(KH2Sora.InputDevice, test ~= "" and test or KH2Sora.PadName and KH2Sora.PadName())
end
local function slotGlyph(i, x, y, n) -- i = the button (core/shortcut.lua), n = the row: the key's number
	local icons, dev = KH2Sora.Hud.data.icons, device()
	local cell = Glyph.slot_cell(icons.buttons, dev, i)
	if not cell then
		scKeys[n] = scKeys[n] or buildText(tostring(n), FONT_H)
		return drawText(scKeys[n], x - 4 * ux, y, unit, SEL[0])
	end
	if not scPolys[cell] then
		local k = SC_ICON / icons.cell[2]
		scPolys[cell] = cellPoly(icons, cell, -icons.cell[1] * k / 2, -SC_ICON / 2, k, k)
	end
	KH2Sora.HudDraw.poly(KH2Sora.Hud.mats.icon, KH2Sora.Hud.data.sheets.icon, scPolys[cell], x, y, unit, WHITE, 0)
end

local function shortPage(P, rows, dt)
	local n, S = #rows, style.short
	if shownPage ~= "short" then
		start("back", P.ag_back); start("sctitle", S[1])
	end
	group("back", P.x, P.y, dt)
	group("sctitle", P.x, P.title_y0 - P.row_step * n, dt)
	for i = 1, n do
		local y = P.row_y0 - P.row_step * (n - i + 1)
		local an = plain(S[i + 1], P.x, y)
		slotGlyph(rows[i].slot or i, ox + (P.x + (an and an.x or 0)) * ux, oy + (y + (an and an.y or 0)) * unit, i)
		if rows[i].name then anchored(textOf(rows[i].name), an, P.x, y, P.label_dx, COL[rows[i].state]) end
	end
end

-- the skateboard's three commands, on the shortcut page's rows (they carry a button), under the menu's own title
local B_ROW = { 2, 3, 5 } -- of style.short: the first, a middle one, the last
local B_BIND = { attack = "+attack", jump = "+jump", square = "+speed" }
local B_CAP = { SPACE = 145, SHIFT = 137 } -- KH2's key caps (DATA fontimage.bar 'icon': core/glyph.lua TEXT)
local B_NAME = { MOUSE1 = "LMB", MOUSE2 = "RMB", MOUSE3 = "MMB" }
local bKeys, bKeysAt, bPolys, bTexts = {}, -1, {}, {}
local cvLayout -- cl_input.lua makes it, after this file
local function boardGlyph(button, x, y)
	local icons, dev = KH2Sora.Hud.data.icons, device()
	local cell
	if dev == "kb" then
		if RealTime() - bKeysAt > 1 or RealTime() < bKeysAt then
			bKeysAt = RealTime()
			for b, bind in pairs(B_BIND) do bKeys[b] = string.upper(input.LookupBinding(bind) or "-") end
		end
		local k = bKeys[button]
		cell = B_CAP[k] or Glyph.key_cell(k)
		if not cell then
			bTexts[k] = bTexts[k] or buildText(B_NAME[k] or k, 13, 21)
			return drawText(bTexts[k], x - 11 * ux, y, unit, SEL[0])
		end
	else
		cvLayout = cvLayout or GetConVar(KH2Sora.LAYOUT_CVAR or "kh2sora_layout")
		local R = Btn.roles(cvLayout and cvLayout:GetString() or "")
		cell = Glyph.slot_cell(icons.buttons, dev, button == "square" and 2 or (button == "attack") == (R.confirm == 0x1) and 3 or 4)
	end
	if not bPolys[cell] then
		local k = SC_ICON / icons.cell[2]
		bPolys[cell] = cellPoly(icons, cell, -icons.cell[1] * k / 2, -SC_ICON / 2, k, k)
	end
	KH2Sora.HudDraw.poly(KH2Sora.Hud.mats.icon, KH2Sora.Hud.data.sheets.icon, bPolys[cell], x, y, unit, WHITE, 0)
end
local function boardPage(P, rows, dt)
	local n, S = #rows, style.short
	if shownPage ~= "board" then start("back", P.ag_back); start("title", P.ag_title) end
	group("back", P.x, P.y, dt)
	group("title", P.x, P.title_y0 - P.row_step * n, dt)
	for i = 1, n do
		local y = P.row_y0 - P.row_step * (n - i + 1)
		local an = plain(S[B_ROW[i]], P.x, y)
		boardGlyph(rows[i].button, ox + (P.x + (an and an.x or 0)) * ux, oy + (y + (an and an.y or 0)) * unit)
		anchored(textOf(rows[i].label), an, P.x, y, P.label_dx, COL[rows[i].state])
	end
end

-- ---------------------------------------------------------------- the Reaction slot
local rcKey, rcText, rcSub, mText, mSub, rcW = nil, nil, nil, nil, nil, nil
local useKey, useAt = nil, -1
local iconPolys, keyTexts = {}, {}

function KH2Sora.CMenuRcUsed()
	if KH2Sora.Hud.ok2 then start("flash", KH2Sora.Hud.data.pieces[style.rc].ag_flash, true) end
end

local function rcGlyph(x, y, unit, c)
	local Hud = KH2Sora.Hud
	local icons = Hud.data.icons
	local dev = device()
	local cell
	if dev == "kb" then
		if RealTime() - useAt > 1 or RealTime() < useAt then
			useKey, useAt = input.LookupBinding("+use"), RealTime()
		end
		cell = Glyph.key_cell(useKey)
		if not cell then -- a key without a cap in KH2's sheet
			local k = string.upper(useKey or "-")
			keyTexts[k] = keyTexts[k] or buildText(k, RC_SUB_H, 20)
			return drawText(keyTexts[k], x - 9 * (KH2Sora.HudDraw.ux or unit), y, unit, SEL[0])
		end
	else
		cell = Glyph.cell(icons.buttons, dev, "triangle", nil)
	end
	local p = iconPolys[cell]
	if not p then -- centred on the slot's circle, as tall as the text cell (Kairi labels_flush)
		local k = FONT_H / icons.cell[2]
		p = cellPoly(icons, cell, -icons.cell[1] * k / 2, -FONT_H / 2, k, k)
		iconPolys[cell] = p
	end
	KH2Sora.HudDraw.poly(Hud.mats.icon, Hud.data.sheets.icon, p, x, y, unit, c or WHITE, 0)
end

-- the same button elsewhere on the screen, h of KH2's units high (a boss's prompt: cl_bosshud.lua)
function KH2Sora.CMenuRcGlyph(x, y, h)
	if not KH2Sora.CMenuActive() then return end
	local HD, L, k = KH2Sora.HudDraw, HudLayout.frame(ScrW(), ScrH()), h / FONT_H
	local was = HD.ux
	HD.ux = L.ux * k
	rcGlyph(x, y, L.unit * k)
	HD.ux = was
end

local function rcSlot(n, dt)
	local R = KH2Sora.Hud.data.pieces[style.rc]
	local y = R.y0 - R.row_step * n
	local sx, sy = ox + R.x * ux, oy + y * unit
	local e = KH2Sora.ReactionSlot and KH2Sora.ReactionSlot.top()
	-- EXE: a command with Flags bit 3 has a group of its own, with "COMBO!" over it for its first 42 frames (DATA comw ag 3, in every look)
	local combo = e and e.combo and R.ag_flag and HudData.has(KH2Sora.HudBake(style.seq), style.seq, { R.ag_flag }) and R.ag_flag or nil
	local key = e and (combo and e.id .. "+" or e.id) or nil
	if key ~= rcKey then
		rcKey = key
		if key then start("rc", combo or R.ag_offered) end
	end
	if e then
		local dim = e.dim or e.glyph and KH2Sora.ShortcutPad ~= nil and KH2Sora.ShortcutPad() -- (FOOTAGE: under L1 every command in the slot is dark)
		KH2Sora.HudDraw.shade = dim and RC_DIM or nil
		local an = group("rc", R.x, y, dt)
		KH2Sora.HudDraw.shade = nil
		local bake = KH2Sora.HudBake(style.seq)
		local g = HudData.agroup(bake, style.seq, R.ag_offered)
		local dx = g and (g[11] or 0) ~= 0 and RC_TEXT_DX_LEFT or RC_TEXT_DX
		local tw = MenuStyle.rcWidth(KH2Sora.CMenuLook(), bake.sheets[R.sheet].scale)
		if tw ~= rcW then rcW, rcText, rcSub = tw, nil, nil end -- another look
		local tx, ty = sx + ((an and an.x or 0) + dx) * ux, sy + (an and an.y or 0) * unit
		if e.glyph then rcGlyph(tx + (RC_GLYPH_DX + MenuStyle.get(KH2Sora.CMenuLook()).rc_dx + FONT_H / 2) * ux, ty, unit, dim and SHADE) end
		local text = e.text or ""
		if text ~= rcText then rcText, mText = text, buildText(text, FONT_H, tw) end
		drawText(mText, tx, ty, unit, dim and COL[5] or SEL[0])
		if e.sub then
			if e.sub ~= rcSub then rcSub, mSub = e.sub, buildText(e.sub, RC_SUB_H, tw) end
			drawText(mSub, tx, ty + (RC_SUB_Y + BASE_UP * RC_SUB_H) * unit, unit, COL[0])
		end
		KH2Sora.ReactionSlot.drawn(e.id)
	end
	if q.flash and not q.flash.done then group("flash", R.x, y, dt) end
end

-- ---------------------------------------------------------------- the spawn menu's preview (cl_menu.lua; menu looks task 6)
-- KH2Sora.CMenuPreview(w, h) -> drawn: call it inside a panel's Paint. The chosen look (loaded here if the menu is not on), the
-- top page with Attack selected; its own clock, so the HUD's groups and the cursor stay as they are. No second look in memory.
local PV_X, PV_Y, PV_W, PV_H = -12, 212, 178, 212 -- the part of KH2's frame shown: every look's backdrop, title and rows (measured)
local PV_ROWS = { "attack", "magic", "items", "drive" }
local pvSt = HudSeq.new(0)
local function pv(ag, x, y)
	pvSt.ag = ag
	local f = HudSeq.frame(KH2Sora.HudBake(style.seq), style.seq, pvSt)
	return KH2Sora.HudDraw.run(style.seq, ag, f, pvSt.t, ox + x * ux, oy + y * unit, unit, 1)
end

-- what the menu may cover (any look, the Reaction slot too): its top, left and right edge, px; nil = this build has no menu (cl_ownlines.lua). A page of more
-- rows than the top one's (Drive 5, Magic 6, Items 8) stands higher by them: the titles of some looks reach as far over their place as the top page's (measured)
local pageRows = 0 -- of the page that is open (paint)
function KH2Sora.CMenuTop()
	if not KH2Sora.Hud.ok2 then return nil end
	local L = HudLayout.frame(ScrW(), ScrH())
	local x, y = HudLayout.px(L, PV_X, PV_Y - KH2Sora.Hud.data.pieces[style.menu].row_step * math.max(0, pageRows - #PV_ROWS), "left")
	return y, x, (HudLayout.px(L, PV_X + PV_W, PV_Y, "left"))
end

function KH2Sora.CMenuPreview(w, h, x0, y0) -- x0, y0: where, in px (nil = 0)
	local Hud = KH2Sora.Hud
	if not Hud.ok2 or not (cvHud and cvHud:GetBool()) then return false end
	followLook()
	local ox0, oy0, unit0, ux0 = ox, oy, unit, ux
	unit = math.min(w / PV_W, h / PV_H)
	ux = unit
	KH2Sora.HudDraw.ux = ux
	ox, oy = (x0 or 0) + (w - PV_W * ux) / 2 - PV_X * ux, (y0 or 0) - PV_Y * unit
	pvSt.t = RealTime() * 60
	local P, n = Hud.data.pieces[style.menu], #PV_ROWS
	pv(P.ag_back, P.x, P.y)
	pv(P.ag_title, P.x, P.title_y0 - P.row_step * n)
	for i, id in ipairs(PV_ROWS) do
		local y = P.row_y0 - P.row_step * (n - i + 1)
		local x = P.x + (i == 1 and P.sel_dx or 0)
		local an
		if i == 1 then
			an = pv(P.ag_row_sel, x, y)
			pv(P.ag_icon_frame, x, y); pv(Params.cmenuIcons.value[1], x, y); pv(P.ag_cursor, x, y)
		else
			an = pv(i == n and P.ag_row_last or P.ag_row, x, y)
		end
		anchored(label(id), an, x, y, P.label_dx, (i == 1 and SEL or COL)[0])
	end
	ox, oy, unit, ux = ox0, oy0, unit0, ux0
	KH2Sora.HudDraw.ux = nil
	return true
end

-- ---------------------------------------------------------------- hooks
local layoutW, layoutH, layout = nil, nil, nil
local was = false
-- D-BOSS-526, EXE (groups: table EXE; DATA comw, in every look): a menu made anew builds its frame up first (ag 7, 35 to 202 GFR by the look), alone, the rows and
-- the title are hidden. That ends when it is over (+0x390) or with all else that comes (cl_hud.lua HudCut), but never in its first picture. Then all is there and the title flashes in
-- (ag 17), once
local OPEN_BACK, OPEN_TITLE = 7, 17
local function opening(P, dt)
	local bake = KH2Sora.HudBake(style.seq)
	if opens == 0 then
		if not HudData.has(bake, style.seq, { OPEN_BACK, OPEN_TITLE }) then opens = nil return false end
		start("open", OPEN_BACK, true)
	elseif q.open.done or KH2Sora.HudCut(m.page ~= "top") then
		opens = nil
		start("back", P.ag_back); start("title", OPEN_TITLE, true)
		return false
	end
	opens = opens + 1
	group("open", P.x, P.y, dt)
	return true
end
local function paint()
	local P = KH2Sora.Hud.data.pieces[style.menu]
	if not was or restart then
		was, restart = true, false
		shownCur, shownSub, shownPage, shownIcon, rcKey = nil, nil, nil, nil, nil
		shownSecond = m.second
		start("back", P.ag_back); start("title", P.ag_title)
		if q.flash then q.flash.done = true end
	end
	local w, h = ScrW(), ScrH()
	if w ~= layoutW or h ~= layoutH then
		layoutW, layoutH, layout = w, h, HudLayout.frame(w, h)
		ox, oy = HudLayout.px(layout, 0, 0, "left")
		unit, ux = layout.unit, layout.ux
	end
	KH2Sora.HudDraw.ux = ux
	local dt = FrameTime()
	pageRows = 0
	HudSeq.advance(rowClock, dt)
	if opens and opening(P, dt) then return end
	local s = state(LocalPlayer(), false)
	local rows = CMenu.rows(m, s)
	if s.board then
		boardPage(P, rows, dt)
		shownPage, shownCur = "board", nil
		return rcSlot(#rows, dt)
	end
	if KH2Sora.ShortcutHeld and KH2Sora.ShortcutHeld() then -- magic task 9
		shortPage(P, KH2Sora.ShortcutRows(s.drive_rows), dt)
		shownPage, shownCur = "short", nil
		return rcSlot(#rows, dt)
	end
	local page = m.page ~= "top" and CMenu.page_rows(m, s) or nil
	pageRows = page and #page or 0
	topPage(P, rows, dt, pageRows)
	if page then
		GEST.title = P.ag_title
		subPage(P, gestPage() and GEST or m.page == "limits" and LIMITS or style[m.page == "drive" and "forms" or m.page], page, dt, m.page == "magic" and KH2Sora.SpellName or m.page == "limit" and limitName or nil)
	elseif shownPage == "drive" or shownPage == "items" or shownPage == "magic" or shownPage == "limit" or shownPage == "gestures" or shownPage == "gestgroup" or shownPage == "limits" then
		start("cursor", P.ag_cursor)
	end
	shownPage = m.page
	rcSlot(#rows, dt)
end
hook.Add("HUDPaint", "kh2sora_cmenu", function()
	if KH2Sora.HudDraw then KH2Sora.HudDraw.shade = nil end -- (left over if the slot's drawing broke)
	if not KH2Sora.CMenuActive() then
		was, pageRows = false, 0
		return
	end
	paint()
	KH2Sora.HudDraw.ux = nil
end)
