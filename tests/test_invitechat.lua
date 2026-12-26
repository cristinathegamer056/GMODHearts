-- The duel invite's chat line (project decision 2026-12-15): with KH2's command menu on, the green Reaction slot says who
-- invites and which buttons, so the invited client keeps the line back; it shows it when that slot is not really drawn.
-- core/duelprompt.lua invite_chat, then sv_duel.lua and cl_reaction.lua under small GMod stubs (no game).
local check = require("lib.check")
local DP = require("kh2sora.core.duelprompt")

check.run("test_invitechat_rule", function()
	local W = DP.INVITE_WAIT
	check.eq(DP.invite_chat({ t = 10 }, 10, false, nil, false), "show", "no menu: at once")
	check.eq(DP.invite_chat({ t = 10 }, 10, false, nil, true), nil, "menu: wait for the slot")
	check.eq(DP.invite_chat({ t = 10 }, 10 + W, true, nil, true), "show", "never drawn")
	check.eq(DP.invite_chat({ t = 10 }, 10 + W, true, 5, true), "show", "drawn for an older invite only")
	local c = { t = 10 }
	check.eq(DP.invite_chat(c, 10 + W, true, 10 + W - 0.02, true), nil, "drawn")
	check.eq(DP.invite_chat(c, 12 + W, true, 12, true), "show", "stopped being drawn while the invite still runs")
	check.eq(DP.invite_chat(c, 12 + W, true, 12 + W, false), "show", "the menu goes (Keyblade away, feature off)")
	check.eq(DP.invite_chat(c, 12 + W, false, 12, true), "drop", "answered or over: never")
	check.eq(DP.invite_chat({ t = 10 }, 10 + W, false, nil, true), "show", "the invite never arrived here: say it")
end)

-- ---------------------------------------------------------------- stubs
local nets, hooks, sent, said, logs, now = {}, {}, {}, {}, {}, 100
local over = {}
local on = { menu = true, sora = true }
local reading, writing
local function ply(id, bot)
	local p = { id = id, nw = {} }
	function p:IsPlayer() return true end
	function p:IsBot() return bot == true end
	function p:Alive() return true end
	function p:Nick() return id end
	function p:UserID() return 1 end
	function p:EyeAngles() return { y = 0 } end
	function p:GetPos() return setmetatable({ x = 0, y = 0, z = 0 }, { __sub = function(a) return a end }) end
	function p:ChatPrint(s) said[#said + 1] = { id, s } end
	function p:SetNW2Entity(k, v) self.nw[k] = v end
	function p:SetNW2Float(k, v) self.nw[k] = v end
	function p:GetNW2Entity(k, d) return self.nw[k] or d end
	function p:GetNW2Float(k, d) return self.nw[k] or d end
	return p
end
local NULL0 = { valid = false }
_G.NULL = NULL0
_G.SERVER = true
_G.IsValid = function(e) return e ~= nil and e.valid ~= false end
_G.CurTime, _G.RealTime = function() return now end, function() return now end
_G.util = { AddNetworkString = function() end }
_G.net = require("lib.netend_stub")({ Receive = function(n, fn) nets[n] = fn end, Start = function(n) writing = { n } end,
	WriteString = function(s) writing[#writing + 1] = s end, WriteEntity = function() end, WriteFloat = function() end,
	Send = function(p) sent[#sent + 1] = { writing[1], p.id, writing[2], writing[3] } end, ReadString = function() return reading end })
_G.hook = { Add = function(ev, n, fn) hooks[ev .. "/" .. n] = fn end }
_G.concommand = { Add = function() end }
_G.cvars = { AddChangeCallback = function() end }
_G.timer = { Create = function() end, Simple = function() end }
_G.player = { GetAll = function() return {} end }
_G.Color = function(...) return { ... } end
_G.GetConVar = function() return { GetBool = function() return true end } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local table0 = require("kh2sora.core.duel").new()
_G.KH2Sora = {
	Say = function(p, l, about, mark) p:ChatPrint(l); said[#said][3], said[#said][4] = about, mark end, OwnLine = function(l, about, mark) said[#said + 1] = { "Bob", l, about, mark } end, OwnLineOver = function(a) over[#over + 1] = a end, OwnCovered = function() return on.covered end,
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	DuelOn = function() return true end, IsSora = function() return on.sora end, HasKeyblade = function() return true end,
	DuelTable = function() return table0 end, CMenuActive = function() return on.menu end,
}

check.run("test_invitechat_server", function() -- the invited client gets the text to show or not; the inviter's line stays
	dofile("addon/kh2sora/lua/kh2sora/sv_duel.lua")
	local a, b, bot = ply("Ann"), ply("Bob"), ply("Bot", true)
	check.eq(KH2Sora.DuelOp(a, "req", b, "test"), true, "invited")
	check.eq(#sent, 1, "one message"); check.eq(sent[1][1] .. " " .. sent[1][2], "kh2sora_duel_invchat Bob", "to him only")
	check.eq(sent[1][3], "Ann challenges you to a duel: E / Triangle (Xbox: Y) accept, R / D-pad Down decline (or !accept / !decline)", "text")
	check.eq(#said, 1, "no chat from the server for him"); check.eq(said[1][1], "Ann", "the inviter's own line")
	check.eq(sent[1][4], "duel 1", "about the inviter"); check.eq(said[1][3], "duel 1", "the inviter's line: about the invited"); check.eq(said[1][4], 1, "it passes")
	said = {}; KH2Sora.DuelOp(b, "accept", nil, "test"); check.eq(#said, 2); for _, l in ipairs(said) do check.eq(l[2] .. l[4], "Duel! Ann vs Bob3", "at once: it has begun") end
	said = {}; KH2Sora.DuelOp(b, "surrender", nil, "test"); check.eq(#said, 2); for _, l in ipairs(said) do check.eq(l[3] .. tostring(l[4]), "duel 1nil", "a result stays") end
	sent = {}
	check.eq(KH2Sora.DuelOp(ply("Cid"), "req", bot, "test"), true, "a bot"); check.eq(#sent, 0, "no net to a bot")
end)

check.run("test_invitechat_client", function()
	local me = ply("Bob")
	_G.LocalPlayer = function() return me end
	dofile("addon/kh2sora/lua/kh2sora/cl_reaction.lua")
	local think, RS, W = hooks["Think/kh2sora_reaction"], KH2Sora.ReactionSlot, DP.INVITE_WAIT
	local ann = ply("Ann")
	local function invite(menu)
		said, on.menu, reading, now = {}, menu, "Ann challenges you", now + 50
		me.nw = { kh2sora_duel_inv = ann, kh2sora_duel_inv_t = now + 10 }
		nets.kh2sora_duel_invchat(); think()
	end
	local function frames(secs, drawn)
		for _ = 1, math.floor(secs * 20 + 0.5) do now = now + 0.05; think(); if drawn then RS.drawn("duel_invite") end end
	end
	invite(false); check.eq(#said, 1, "no menu: at once"); check.eq(said[1][2], "Ann challenges you", "the same line")
	frames(3, false); check.eq(#said, 1, "once")
	invite(true); check.eq(#said, 0, "menu: not yet"); RS.drawn("duel_invite"); frames(5, true); check.eq(#said, 0, "the slot says it")
	me.nw = {}; frames(3, false); check.eq(#said, 0, "answered: nothing afterwards")
	invite(true); frames(W + 0.1, false); check.eq(#said, 1, "HUD hidden: the line comes")
	invite(true); RS.drawn("duel_prompt"); frames(W + 0.1, false); check.eq(#said, 1, "another slot entry does not count")
	invite(true); frames(1, true); frames(W + 0.1, false); check.eq(#said, 1, "hidden later, the invite still runs")
	check.eq(said[1][3] .. said[1][4], "Ann challenges you3", "with its marks (the stub reads one text for all)")
	over = {}; frames(1, false); check.eq(#over, 0, "it still runs"); me.nw = {}; frames(0.2, false); check.eq(#over, 1, "over: said once"); frames(1, false); check.eq(#over, 1)
	invite(true); on.covered = true; frames(W + 0.1, true); check.eq(#said, 1, "the slot is drawn, but under the Q menu: nobody sees it"); on.covered = false
	over = {}; me.nw.kh2sora_duel_inv = ply("Cid"); frames(0.2, false); check.eq(#over, 1, "another one's invite came in its place")
	-- on the skateboard: at once, for Grind may have the slot, and with the way to answer that there is
	KH2Sora.BoardMode = function() return "board_roll" end
	invite(true); check.eq(#said, 1); check.eq(said[1][2], "Ann challenges you", "a line without buttons stays")
	reading = "Ann: E / e challenges you to a duel: E / Triangle (Xbox: Y) accept, R / D-pad Down decline (or !accept / !decline)"
	said = {}; now = now + 50; me.nw = { kh2sora_duel_inv = ann, kh2sora_duel_inv_t = now + 10 }; nets.kh2sora_duel_invchat(); think()
	check.eq(said[1][2], "Ann: E / e challenges you to a duel: get off the skateboard first, or type !accept (or !decline)")
	KH2Sora.BoardMode = nil
end)
