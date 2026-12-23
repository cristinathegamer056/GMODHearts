KH2Sora = KH2Sora or {}
-- GMod's chat box (left, 275 to 395 of 480 lines) lies over KH2's command menu. While the KH2 HUD is shown it stands over the menu instead, and goes
-- back to its own place some seconds after (decided, 2026-12-22; D-HUD-63). Only up and down, only the game's own box, only this client.
-- GMod can say where the box is (chat.GetChatBoxPos) but not put it anywhere, so the engine's own panel "HudChat" is moved. Left alone:
-- when the game's chat is hidden (another addon has its own), when somebody else has moved it, while a message is typed, when there is no such
-- panel or the box does not follow it (then put back, said once; tried again after a change of the resolution), when it is beside the menu. The client's own kh2sora_chat_up 0 = never.
local cv = CreateClientConVar("kh2sora_chat_up", "1", true, false, "1 = the chat box stands over KH2's command menu while you are Sora (this client only)", 0, 1)
local GAP = 8        -- px at 1080 lines between the two (ours)
local BACK = 3       -- s without the HUD before it goes back: a death, another weapon for a moment (ours)
local CHECK = 0.25   -- s between two looks
local NAME = "HudChat" -- the engine's (client.dll, resource/UI/BaseChat.res)

local AGAIN = 10     -- times the game may put it back in its own place before it is left there (ours)

-- { box = the panel, own = its own place { x, y }, set = ours, off, offAt, again, sw, sh }: on KH2Sora, so that a Lua refresh knows them
KH2Sora.ChatUp = KH2Sora.ChatUp or { again = 0 }
local S = KH2Sora.ChatUp
local typing, nextAt = false, 0

local function find(p, depth)
	if not IsValid(p) then return nil end
	if p.GetName and p:GetName() == NAME then return p end
	if depth <= 0 or not p.GetChildren then return nil end
	for _, c in ipairs(p:GetChildren()) do
		local r = find(c, depth - 1)
		if r then return r end
	end
end
local function giveUp(why)
	S.off = true
	KH2Sora.Log("CHAT stays in its place: %s", why)
end
local function near(a, b) return math.abs(a - b) <= 1 end
local function isAt(p)
	local x, y = chat.GetChatBoxPos()
	return near(x, p[1]) and near(y, p[2])
end
local function back()
	if S.set and S.own and IsValid(S.box) and isAt(S.set) then S.box:SetPos(S.own[1], S.own[2]) end -- (moved by somebody else since: theirs)
	S.own, S.set, S.again = nil, nil, 0
end

hook.Add("Think", "kh2sora_chatup", function()
	local now = RealTime()
	if now < nextAt and nextAt - now <= CHECK or typing then return end
	nextAt = now + CHECK
	if ScrW() ~= S.sw or ScrH() ~= S.sh then -- the engine has laid it out anew
		S.sw, S.sh, S.own, S.set, S.off, S.again = ScrW(), ScrH(), nil, nil, false, 0
	end
	if S.off then return end
	if not (chat and chat.GetChatBoxPos and chat.GetChatBoxSize and vgui) then return giveUp("this Garry's Mod cannot say where it is") end
	local top, left, right
	if cv:GetBool() and KH2Sora.HudOn and KH2Sora.HudOn() and KH2Sora.CMenuTop then top, left, right = KH2Sora.CMenuTop() end
	if not top then
		if not S.set then return end
		S.offAt = S.offAt or now
		if now - S.offAt >= BACK or not cv:GetBool() then back() end
		return
	end
	S.offAt = nil
	if S.set then
		if isAt(S.set) then
			S.set.fresh = nil
			return
		end
		local own, fresh = S.own, S.set.fresh
		S.own, S.set = nil, nil
		if fresh then -- the panel is not what is seen
			S.box:SetPos(own[1], own[2])
			return giveUp("the box does not follow its panel")
		end
		if not isAt(own) then S.off = true return end -- somebody else has moved it: theirs
		S.again = S.again + 1 -- the game itself has put it back
		if S.again > AGAIN then return giveUp("the game keeps putting it back") end
	end
	if hook.Run("HUDShouldDraw", "CHudChat") == false then return end
	local x, y = chat.GetChatBoxPos()
	local w, h = chat.GetChatBoxSize()
	if x >= right or x + w <= left then return end -- beside the menu
	local want = math.max(0, math.floor(top - GAP * S.sh / 1080 - h))
	if y <= want then return end
	S.box = IsValid(S.box) and S.box or find(vgui.GetWorldPanel(), 4) or GetHUDPanel and find(GetHUDPanel(), 3)
	if not S.box then return giveUp("no panel " .. NAME) end
	S.own, S.set = { x, y }, { x, want, fresh = true }
	S.box:SetPos(x, want)
end)
hook.Add("StartChat", "kh2sora_chatup", function() typing = true end)
hook.Add("FinishChat", "kh2sora_chatup", function() typing = false end)
hook.Add("ShutDown", "kh2sora_chatup", back)
