-- core/fxready.lua's glue (D-FX-26): from a boss's spawn on, what this player can use in the fight is decoded and smoothed in the background, a
-- small share of each frame, and stays until no boss is left. Where bosses are on, the spells and the forms his gauge nearly pays (all of them, and that boss's own effects, when he has fought one in the last 14 days; given back when no boss is called for ten minutes) are made ready some seconds after he
-- has become Sora, before any boss is there (not on 32 bits), and stay as long as he is. cl_magic.lua does it for the spells, cl_fx.lua for the forms.
--   KH2Sora.FxReady.fight() -> bool   a fight of his runs ; .held() -> bool   that, or he may have one soon ; .lean -> bool ; .forms() -> { form id .. }   the forms in his Drive list (Anti Form only if he put it there)
--   KH2Sora.FxReady.all() -> bool   a fight, or he has fought lately ; .boss() -> name | nil   the one he fought last, while none is here: cl_bossfx.lua
--   KH2Sora.FxReady.waits() -> bool   the spells are not decoded yet: the forms come after them
--   KH2Sora.FxReady.intro() -> bool   the scene at his start, while he waits (core/bossintro.lua): a larger share (cl_fx.lua small)
-- And what the first Drive reads from the disk in one frame (34 ms measured, a third of it more in the next ones): the form's models and its tables (bone scale,
-- blade, sounds), one piece a frame; the models of who he plays as and of the Keyblades he holds now. kh2sora_debug_fx 1: "FX ready piece <what> ms=%.1f"
-- One line a fight: "kh2sora: FX ready for the fight after %.1f s: spells n=%d MB=%.1f, forms n=%d MB=%.1f, pieces %d"
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Ready = include("kh2sora/core/fxready.lua")
local Forms = include("kh2sora/core/forms.lua")
local BossIntro = include("kh2sora/core/bossintro.lua")

local cvLate = CreateClientConVar("kh2sora_test_fxlate", "0", false, false, "TEST ONLY: 1 = in a boss fight too, spells and forms are decoded when they are first used")
local cvBosses, cvFx, cvDebug = GetConVar("kh2sora_feature_bosses"), GetConVar("kh2sora_feature_fx"), GetConVar("kh2sora_debug_fx")
local R, L, at = Ready.new(), Ready.list(), -1
local M = { lean = Ready.lean(jit and jit.arch) }
local COOKIE = "kh2sora_fought"
local last = Ready.fought(cookie and cookie.GetString(COOKIE), os.time())
local told = nil -- what the line was written for
local K = {} -- Ready.given
KH2Sora.FxReady = M

function M.held() return R.held end
function M.fight() return R.fight == true end
function M.all() return R.fight == true or R.held == true and last ~= nil and not K.gone end
function M.boss() return R.held and not R.fight and not K.gone and last or nil end
local function bool(n)
	local cv = GetConVar(n)
	return cv ~= nil and cv:GetBool()
end
function M.forms()
	local out, anti = {}, KH2Sora.AntiPick ~= nil and KH2Sora.AntiPick()
	for id, d in pairs(Forms.DEFS) do if d.cost and (not d.noMenu or anti) and Forms.enabled(id, bool) then out[#out + 1] = id end end
	table.sort(out)
	return out
end
function M.waits()
	local s = R.held and KH2Sora.MagicDecoded and KH2Sora.MagicDecoded()
	return s ~= nil and s ~= false and s.busy
end

function M.intro()
	local me = LocalPlayer()
	if not (R.fight and IsValid(me)) then return false end
	local t0 = me:GetNW2Float("kh2sora_introt", 0)
	return Ready.intro(CurTime(), t0, BossIntro.read(me:GetNW2String("kh2sora_intro", ""), t0).len)
end

local function pieces(me)
	for _, id in ipairs(M.forms()) do
		local need, key = KH2Sora.FormNeeds and KH2Sora.FormNeeds(me, id), Forms.name(id)
		if need then
			for _, path in ipairs(need) do Ready.add(L, path, function() KH2Sora.FormWarm(path) end) end
			Ready.add(L, key .. " scale", function() KH2Sora.FormKeys(key) end)
			Ready.add(L, key .. " blade", function() KH2Sora.FX.form_blade(key) end)
			Ready.add(L, key .. " sounds", function() if KH2Sora.Sound and KH2Sora.Sound.form_ready then KH2Sora.Sound.form_ready(id) end end)
		end
	end
end

local function mine()
	local me = LocalPlayer()
	return IsValid(me) and me.GetNW2Entity ~= nil and IsValid(me:GetNW2Entity("kh2sora_boss", NULL))
end
hook.Add("Think", "kh2sora_fxready", function()
	local now = UnPredictedCurTime()
	if L.q[1] and (R.fight or now >= at) then -- (before one: with the steps below, four a second)
		local t = SysTime()
		local what, err = Ready.one(L)
		if err then KH2Sora.Log("FX ready piece %s failed: %s", what, err)
		elseif cvDebug and cvDebug:GetBool() then KH2Sora.Log("FX ready piece %s ms=%.1f", what, (SysTime() - t) * 1000) end
	end
	if now < at and now > at - 1 then return end
	at = now + 0.25
	local on = cvBosses ~= nil and cvBosses:GetBool() and cvFx ~= nil and cvFx:GetBool() and not cvLate:GetBool()
	local any = on and KH2Sora.BossList ~= nil and KH2Sora.BossList()[1] ~= nil
	local me = LocalPlayer()
	-- (a server without a boss in its build: no fight can come)
	local pre = on and not M.lean and GetGlobal2String ~= nil and GetGlobal2String("kh2sora_boss_list", "") ~= "" and IsValid(me) and KH2Sora.IsSora ~= nil and KH2Sora.IsSora(me)
	Ready.step(R, now, any and mine(), any, pre)
	if R.fight or R.held and last then
		local was = K.gone
		if Ready.given(K, now, R.fight, told == "a fight to come" and R.said) and not was then KH2Sora.Log("FX ready: no boss for a while, his effects and the forms the gauge does not pay are given back, the spells stay") end
	end
	local what = R.fight and "the fight" or M.all() and "a fight to come" or nil
	if not what then told = nil return end
	if what ~= told then
		told, R.said, R.since = what, nil, now
		if R.fight then
			local b = me:GetNW2Entity("kh2sora_boss", NULL)
			local name = IsValid(b) and b.GetBossName and b:GetBossName() or ""
			if name ~= "" then
				last = name
				if cookie then cookie.Set(COOKIE, Ready.fight_text(name, os.time())) end
			end
		end
	end
	pieces(me)
	if last and not R.fight and KH2Sora.ArenaWarm then KH2Sora.ArenaWarm(function(key, fn) Ready.add(L, key, fn) end, last) end -- the glass platform's pictures
	if R.said or now - R.since < 2 or L.q[1] then return end -- (2 s: both have asked by then)
	local s, f = KH2Sora.MagicDecoded and KH2Sora.MagicDecoded(), KH2Sora.FX and KH2Sora.FX.decoded and KH2Sora.FX.decoded()
	if s and (s.busy or s.rough) or not f or f.busy then return end
	R.said = true
	KH2Sora.Log("FX ready for %s after %.1f s: spells n=%d MB=%.1f, forms n=%d MB=%.1f, pieces %d", what, now - R.since, s and s.n or 0, s and s.mb or 0, f.n, f.mb, L.n)
end)
