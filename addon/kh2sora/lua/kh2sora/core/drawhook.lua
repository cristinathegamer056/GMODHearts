-- Other addons' hooks on the drawing of a player. Pure: no GMod globals.
-- GMod calls PrePlayerDraw's hooks in its table's order (any), and ends at the first one that answers something or breaks; the engine then asks one thing
-- only: is it true (the player is not drawn). So a hook that answers false hides nobody, but ours behind it never run: a Drive Form then looks like
-- normal Sora (a player's film, 2026-12-24; rebuilt with 1.2.0). The guard makes "not true" no answer at all. true stays true: whoever hides a player still does.
--   DrawHook.OURS = our own PrePlayerDraw hooks
--   DrawHook.EVENTS = { { event, hides = true still counts } } (PostPlayerDraw's answer means nothing to the engine, but ends the chain too)
--   DrawHook.guard(f, memo, say, hides, wrong) -> f2   wrong() at each answer that would have stopped ours and at each error; say(kind, value): "answer" once per memo, "error" once per memo and text (ERRORS texts at the most).
--     memo = {} is kept per event and name, not per function: a hook may be added anew each picture
--   DrawHook.wrap(hooks, skip, done, make) -> n      guards every hook of one event that is not guarded yet
--     hooks = name -> function; skip(name) = ours, or an object that is gone; done = set of guards (weak); make(name, f) -> the guard, added in f's place
--   DrawHook.CHAT                                    the chat lines (ours)
local DrawHook = {}

DrawHook.OURS = { "kh2sora_draworigin", "kh2sora_standin", "kh2sora_parts", "kh2sora_weapons", "kh2sora_gunpose_out" }
DrawHook.EVENTS = { { "PrePlayerDraw", hides = true }, { "PostPlayerDraw", hides = false } }
-- all four ours:
DrawHook.GIVE_UP = 60 -- pictures in a row with a Sora drawn without ours, until the chat line
DrawHook.LOST = 2 -- s he should be on the screen and is not drawn (or not our parts of him), until the other hooks are looked into
DrawHook.TRIAL, DrawHook.AGAIN = 1, 30 -- s they are looked into; s until the next time when none was at fault
DrawHook.ERRORS = 5
DrawHook.CHAT = {
	stopped = "Another addon keeps GMODHearts from drawing Sora, so a Drive Form can look like normal Sora. The console names it (DRAWHOOK).",
	unknown = "GMODHearts cannot draw Sora as it should, so a Drive Form can look like normal Sora. If you have other addons, try without them.",
	broken = "This Drive Form could not be drawn, so you see normal Sora. The console says why (a kh2sora line).",
	nomodel = "The look of this Drive Form is missing in your GMODHearts files, so you see normal Sora. Please run GMODHearts Setup again.",
}

function DrawHook.guard(f, memo, say, hides, wrong)
	local function after(ok, a)
		if not ok then
			if wrong then wrong() end
			local s = tostring(a)
			memo.errors, memo.n = memo.errors or {}, memo.n or 0
			if not memo.errors[s] and memo.n < DrawHook.ERRORS then
				memo.errors[s], memo.n = true, memo.n + 1
				say("error", s)
			end
			return nil
		end
		if a == true and hides then return true end
		if a == nil then return nil end
		if wrong then wrong() end
		if not memo.answer then
			memo.answer = true
			say("answer", a)
		end
		return nil
	end
	return function(...) return after(pcall(f, ...)) end
end

function DrawHook.wrap(hooks, skip, done, make)
	local names = nil -- (looked at before each picture: no table while there is nothing new)
	for name, f in pairs(hooks or {}) do
		if not done[f] and not skip(name) then
			names = names or {}
			names[#names + 1] = name
		end
	end
	if not names then return 0 end
	for _, name in ipairs(names) do
		local f = hooks[name]
		done[make(name, f)] = true
		if hooks[name] == f then done[f] = true end -- not taken: left alone
	end
	return #names
end

return DrawHook
