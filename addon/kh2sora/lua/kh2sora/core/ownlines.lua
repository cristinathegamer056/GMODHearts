-- GMODHearts' own chat lines, shown a second time over KH2's command menu (D-HUD-63): which are there, for how long, how they stack. Pure: no GMod
-- globals. Under GMod: include("kh2sora/core/ownlines.lua") (cl_ownlines.lua draws them; all numbers are ours).
--   OwnLines.new() -> st
--   OwnLines.add(st, text, now)        a line that is there already starts anew at the bottom, it is not shown twice (nor does it blink)
--   OwnLines.step(st, now, dt)         once for each picture they are drawn in: only that time counts, so what comes during a scene or under a menu waits
--   OwnLines.expire(st, now)           what nobody has seen for WAIT s is dropped (it is in the chat), and what was on the screen, GONE s after that
--   OwnLines.wrap(text, width, measure) -> { row .. }     measure(s) -> px; a word wider than a row is cut
--   OwnLines.stack(st, room, heightOf) -> { { line, y, a } .. }   newest at the bottom (y = its top, up from 0 = the lowest edge, negative), a = 0..1;
--       what does not fit into room px is left out, the oldest first
local OwnLines = { MAX = 4, WAIT = 12, GONE = 30, FADE = 0.4, STAY = 5, PER_CHAR = 0.05, LONGEST = 14 }

function OwnLines.new() return {} end

local function life(text) return math.min(OwnLines.LONGEST, OwnLines.STAY + #text * OwnLines.PER_CHAR) end

function OwnLines.add(st, text, now)
	text = tostring(text or "")
	if text == "" then return end
	local old
	for i = #st, 1, -1 do if st[i].text == text then old = table.remove(st, i) end end
	local age = old and math.min(old.age, OwnLines.FADE) or 0 -- as bright as it was
	st[#st + 1] = { text = text, born = now, seen = old and old.seen, age = age, life = life(text) + age }
	while #st > OwnLines.MAX do table.remove(st, 1) end
end

function OwnLines.expire(st, now)
	for i = #st, 1, -1 do
		local l = st[i]
		if l.seen and now - l.seen > OwnLines.GONE or not l.seen and now - l.born > OwnLines.WAIT then table.remove(st, i) end
	end
end

function OwnLines.step(st, now, dt)
	local still = math.max(0, dt - 0.1) -- his game stood still: nobody has read, and nothing gets older by it
	for _, l in ipairs(st) do l.born, l.seen = l.born + still, l.seen and l.seen + still end
	OwnLines.expire(st, now)
	dt = math.max(0, math.min(dt, 0.1))
	for i = #st, 1, -1 do
		local l = st[i]
		l.age, l.seen = l.age + dt, now
		if l.age >= l.life then table.remove(st, i) end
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

function OwnLines.stack(st, room, heightOf)
	local out, y = {}, 0
	for i = #st, 1, -1 do
		local l = st[i]
		local h = heightOf(l)
		if y + h > room and #out > 0 then break end
		y = y + h
		out[#out + 1] = { line = l, y = -y, a = math.max(0, math.min(1, l.age / OwnLines.FADE, (l.life - l.age) / OwnLines.FADE)) }
	end
	return out
end

return OwnLines
