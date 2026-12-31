-- GMODHearts' own messages in our box over KH2's command menu (D-HUD-63): which are there, for how long, how they stack, and which of them must go to the
-- chat because the box cannot be seen. Each message is in ONE of the two, never in both and never in neither. Pure: no GMod globals. Under GMod:
-- include("kh2sora/core/ownlines.lua") (cl_ownlines.lua draws them; all numbers are ours).
--   OwnLines.new() -> st
--   OwnLines.add(st, text[, about, mark]) -> text | nil      about = what it is about (a duel with somebody), mark = PASSES (it is pointless once a later line
--       about the same comes: gone then, if nobody has seen it) + SOON_MARK (to be answered or acted on within seconds: chat after SOON s behind a menu too,
--       and a full box makes room at once). A line that is there already starts anew at the bottom, it is not shown twice (nor does it blink); a text comes
--       back when too many wait: the oldest of them, for the chat
--   OwnLines.drop(st, about[, all])           what passes and is about that is over: gone, if nobody has seen it. all: whatever is about that, seen or not
--   OwnLines.think(st, dt, how) -> { text .. } | nil      once a picture; back come the lines for the chat. how = "box": it is on the screen; "wait": a menu, a
--       scene or the white is over it: they wait, WAIT s at most; "none": it cannot be shown: chat after SOON s (the HUD may be on its way); "off": chat at once.
--       A line that has been on the screen is not for the chat any more: it goes on afterwards, or is dropped GONE s later
--   OwnLines.step(st, dt, room, heightOf[, only])     once for each picture they are drawn in: only that time counts. Lets waiting lines in, the oldest first: MAX at
--       most, as many as fit into room px (one always). No place: the oldest goes as soon as half its time is over
--       only = true: a boss's start scene has the screen, nothing but SOON_MARK lines is shown (stack too); the others neither come nor grow older
--   OwnLines.wrap(text, width, measure) -> { row .. }     measure(s) -> px; a word wider than a row is cut
--   OwnLines.stack(st, room, heightOf[, only]) -> { { line, y, a } .. }   newest at the bottom (y = its top, up from 0 = the lowest edge, negative), a = 0..1;
--       what does not fit into room px is left out, the oldest first
local OwnLines = { MAX = 4, QUEUE = 8, SOON = 1.5, WAIT = 60, GONE = 30, FADE = 0.4, STAY = 5, PER_CHAR = 0.05, LONGEST = 14, SEEN = 1, PASSES = 1, SOON_MARK = 2 }
local STALL = 0.1 -- s, a longer picture counts as this: his game stood still, nobody has read and nothing is late by it

function OwnLines.new() return {} end

local function life(text) return math.min(OwnLines.LONGEST, OwnLines.STAY + #text * OwnLines.PER_CHAR) end

function OwnLines.drop(st, about, all)
	if not about then return end
	for i = #st, 1, -1 do if (all or st[i].passes and not st[i].on) and st[i].about == about then table.remove(st, i) end end
end

function OwnLines.add(st, text, about, mark)
	text = tostring(text or "")
	if text == "" then return nil end
	if about == "" then about = nil end
	OwnLines.drop(st, about)
	local l
	for i = #st, 1, -1 do if st[i].text == text then l = table.remove(st, i) end end
	l = l or { text = text, age = 0 } -- on = it has been on the screen
	l.age = math.min(l.age, OwnLines.FADE) -- as bright as it was
	l.life, l.waited, l.out, l.away = life(text) + l.age, 0, 0, 0
	l.about, l.passes, l.soon = about, (mark or 0) % 2 == 1, (mark or 0) >= OwnLines.SOON_MARK
	st[#st + 1] = l
	local n, first = 0, nil
	for i, o in ipairs(st) do if not o.on then n, first = n + 1, first or i end end
	return n > OwnLines.QUEUE and table.remove(st, first).text or nil
end

function OwnLines.think(st, dt, how)
	dt = math.max(0, math.min(dt, STALL))
	local out, n = nil, 0
	for i = 1, #st do
		local l = st[i]
		local go, tell = false, false
		if how == "box" then
			l.out, l.away = 0, 0
		elseif l.on then
			l.away = l.away + dt
			go = how == "off" or l.away > OwnLines.GONE
			tell = go and l.age < OwnLines.SEEN -- (a blink of it: nobody has read that)
		else
			if how == "none" or l.soon then l.out = l.out + dt else l.waited = l.waited + dt end
			go = how == "off" or l.out > OwnLines.SOON or l.waited > OwnLines.WAIT
			tell = go
		end
		if tell then out = out or {}; out[#out + 1] = l.text end
		st[i] = nil
		if not go then n = n + 1; st[n] = l end
	end
	return out
end

function OwnLines.step(st, dt, room, heightOf, only)
	dt = math.max(0, math.min(dt, STALL))
	local n, sum, oldest = 0, 0, nil
	for i = #st, 1, -1 do
		local l = st[i]
		if l.on and (l.soon or not only) then
			l.age = l.age + dt
			if l.age >= l.life then table.remove(st, i) else n, sum, oldest = n + 1, sum + heightOf(l), l end
		end
	end
	for turn = 1, only and 1 or 2 do -- (those for now first)
		for _, l in ipairs(st) do
			if not l.on and (turn == 2 or l.soon) then
				local h = heightOf(l)
				if n > 0 and (n >= OwnLines.MAX or sum + h > room) then
					if l.soon or oldest.age >= oldest.life / 2 then oldest.life = math.min(oldest.life, oldest.age + OwnLines.FADE) end
					return
				end
				l.on, n, sum, oldest = true, n + 1, sum + h, oldest or l
			end
		end
	end
end

-- the longest beginning of s (whole UTF-8 letters) that fits
local function head(s, width, measure)
	local n = 0
	for i = 1, #s do
		local b = s:byte(i + 1)
		if not b or b < 0x80 or b >= 0xc0 then
			if n > 0 and measure(s:sub(1, i)) > width then break end
			n = i
		end
	end
	return n
end
function OwnLines.wrap(text, width, measure)
	local rows = {}
	for part in (text .. "\n"):gmatch("(.-)\n") do
		local row = ""
		for word in part:gmatch("%S+") do
			local try = row == "" and word or row .. " " .. word
			if measure(try) <= width then
				row = try
			else
				if row ~= "" then rows[#rows + 1] = row end
				while measure(word) > width do
					local n = head(word, width, measure)
					if n >= #word then break end
					rows[#rows + 1], word = word:sub(1, n), word:sub(n + 1)
				end
				row = word
			end
		end
		if row ~= "" then rows[#rows + 1] = row end
	end
	return rows
end

function OwnLines.stack(st, room, heightOf, only)
	local out, y = {}, 0
	for i = #st, 1, -1 do
		local l = st[i]
		if l.on and (l.soon or not only) then
			local h = heightOf(l)
			if y + h > room and #out > 0 then break end
			y = y + h
			out[#out + 1] = { line = l, y = -y, a = math.max(0, math.min(1, l.age / OwnLines.FADE, (l.life - l.age) / OwnLines.FADE)) }
		end
	end
	return out
end

return OwnLines
