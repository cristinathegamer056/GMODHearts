-- The small welcome for new players: three cards (decided, 2026-12-26). Who gets it, when it may come, what stands on the cards, what a press does. Pure: no GMod
-- globals (glue and drawing: cl_welcome.lua; tests/test_welcome.lua). What a card says must be true for this player: what is off, or not in his build, is not on it.
--   W.due(mark, known) -> bool       mark = data/kh2sora/welcome.txt ("wait" = begun, "nobuild" = he was only a stand-in figure, "1" = done | nil), known = he was Sora on this PC before (was_sora.txt is there)
--   W.wait(s) -> why | nil           may it not come by itself now. s = { sora, alive, ground, still, vehicle, boss, server_boss, duel, invite, hit, enemy, load, menu, engine, board, held }
--   W.calm(st, ok, dt) -> bool       ok for W.CALM seconds without a break
--   W.danger(s, hand) -> why | nil   it closes itself, for he stands there unprotected. hand = he opened it himself: an enemy near is his own choice, a hit is not
--   W.cut(st) -> bool                closed so: does it come back (W.BREAKS)
--   W.key(bind) -> id | nil          a key as Garry's Mod names it ("MOUSE1", "SPACE", "q") -> a button's id
--   W.cell(id, buttons, pc, dev) -> cell of KH2's icon sheet | nil    pc = the PC version's sheet; the disc's build has only some (DATA fontimage.bar 'icon', read off both sheets)
--   W.cards(env) -> { card, card, card }      card = { title, sub, foot, note, pick = { q, on, options = { { "jp", words }, { "west", words } } }, cells = { { keys = { id .. }, title, sub } .. },
--                                             tiles = { { pic, title, text } .. } }
--     env = { dev "ps" | "xbox" | "kb", pad (one is connected), engine (it comes through Garry's Mod), layout, who, bind(command) -> its key | nil,
--             menu (KH2's command menu), attack, lock, guard, roll, magic, spell, spell_at (a shortcut: its name, its button 1..4), abil (his ability screen), items, blades (how many) | nil,
--             blades_locked, roxas, costumes, music, drive, drive_full, bosses = { "Data Roxas" .. }, boss_may (he may call one), friends (others are here),
--             town "here" | "map" | nil, tram, board, npcs (he may call some), enemies (the server has Heartless and Nobodies, and he may call them) }
--   W.new() -> st ; W.route(st, cards, ev) -> { layout, sound, close = "done" | "skip" }   ev: left right prev next confirm skip, pick = "jp" | "west", go = a card
--   W.skip(st, down, dt) -> bool     the skip button must be held (decided, 2026-12-26: who knows the American buttons presses Cross to go on): true = W.SKIP s long. st.skip = 0 .. 1.
--                                    Let go before: W.hinted(st) for W.HINT s ; W.tap(st) = pressed and let go between two frames
local W = { CALM = 2, BREAKS = 3, SKIP = 0.5, HINT = 2 } -- ours

function W.due(mark, known) return mark == "wait" or mark == "nobuild" or mark == nil and not known end

local ALWAYS = { "vehicle", "boss", "duel", "invite", "hit", "load", "menu" }
local function base(s)
	if not s.sora then return "notsora" end
	if not s.alive then return "dead" end
	for _, k in ipairs(ALWAYS) do if s[k] then return k end end
end
function W.danger(s, hand) return base(s) or not hand and s.enemy and "enemy" or nil end
function W.wait(s)
	local why = W.danger(s, false)
	if why then return why end
	for _, k in ipairs({ "server_boss", "engine", "board", "held" }) do if s[k] then return k end end
	return not s.ground and "air" or not s.still and "moves" or nil
end
function W.calm(st, ok, dt)
	st.t = ok and (st.t or 0) + dt or 0
	return st.t >= W.CALM
end
function W.cut(st)
	st.n = (st.n or 0) + 1
	return st.n < W.BREAKS
end

-- ---------------------------------------------------------------- buttons
local MOUSE = { MOUSE1 = "mouse_l", MOUSE2 = "mouse_r", MOUSE3 = "mouse_w", MWHEELUP = "mouse_w", MWHEELDOWN = "mouse_w" }
function W.key(bind)
	if not bind or bind == "" then return nil end
	bind = bind:upper()
	return MOUSE[bind] or "key:" .. bind
end

local BOTH = { RB = 30, LB = 32, R1 = 71, L1 = 73, ["key:SHIFT"] = 137, ["key:SPACE"] = 145 }
local PC = { View = 20, Menu = 21, OPTIONS = 80, mouse_l = 190, mouse_r = 191, mouse_w = 192, ["key:RSHIFT"] = 138, ["key:CTRL"] = 139, ["key:RCTRL"] = 140, ["key:ALT"] = 141,
	["key:RALT"] = 142, ["key:ENTER"] = 143, ["key:BACKSPACE"] = 144, ["key:ESCAPE"] = 146, ["key:INS"] = 147, ["key:DEL"] = 148 }
function W.cell(id, buttons, pc, dev)
	local c = buttons[id] or BOTH[id]
	if c then return c end
	local k = id:match("^key:(.+)$")
	if k and k:match("^%u$") then return 111 + k:byte() - 65 end
	if not pc then return nil end
	if id == "dpad" then return dev == "xbox" and 61 or 83 end
	if k and k:match("^%d$") then return 149 + (tonumber(k) - 1) % 10 end
	local f = k and tonumber(k:match("^F(%d+)$"))
	return f and f >= 1 and f <= 12 and 177 + f or PC[id]
end

local PAD = {
	ps = { cross = "ps_cross", circle = "ps_circle", square = "ps_square", tri = "ps_triangle", l1 = "L1", r1 = "R1", options = "OPTIONS", create = "Create", CROSS = "Cross", CIRCLE = "Circle" },
	xbox = { cross = "xb_a", circle = "xb_b", square = "xb_x", tri = "xb_y", l1 = "LB", r1 = "RB", options = "Menu", create = "View", CROSS = "A", CIRCLE = "B" },
}
local FACE = { "tri", "square", "cross", "circle" } -- core/shortcut.lua's order

-- ---------------------------------------------------------------- the cards
local function list(t, last) -- "a, b and c"; last = ", " | " or "
	if #t < 2 then return t[1] or "" end
	return table.concat(t, ", ", 1, #t - 1) .. last .. t[#t]
end
local function some(...) -- { cond, word, cond, word .. } -> the words that count
	local a, o = { ... }, {}
	for i = 1, #a, 2 do if a[i] then o[#o + 1] = a[i + 1] end end
	return o
end
local NOKEY = "no key yet: Options, Keyboard"

local function controls(env, P, bind)
	local c = { title = env.who == "roxas" and "You are Roxas now!" or "You are Sora now!", cells = {} }
	local west = env.layout == "west"
	if P then
		c.pick = { q = "Which button attacks?", on = west and "west" or "jp", options = { { "jp", P.CIRCLE .. " (Japanese)" }, { "west", P.CROSS .. " (American)" } } }
	elseif env.pad then
		c.sub = "Your controller is ready: press a button on it, and this page changes."
	else
		c.sub = "Do you have a controller? Plug it in and press a button: this page changes."
	end
	local function add(on, title, sub, pad, key)
		if not on then return end
		local k = not P and key and W.key(bind(key))
		c.cells[#c.cells + 1] = { title = title, sub = not P and key and not k and NOKEY or sub, keys = P and pad or { k or nil } }
	end
	add(env.attack, "Attack", "press again for a combo", P and { west and P.cross or P.circle }, "+attack")
	local what = some(env.magic, "magic", env.items, "items", env.drive, "Drive Forms")
	add(env.menu, "Command menu", #what > 0 and list(what, ", ") or "Attack and more", P and { "dpad" }, "invnext")
	add(true, "Jump", "hold it to jump higher", P and { west and P.circle or P.cross }, "+jump")
	add(env.lock, "Lock on", "again to let go", P and { P.r1 }, "+attack2")
	add(env.guard or env.roll, env.guard and "Guard" or "Dodge Roll", env.guard and (env.roll and "while you run: Dodge Roll" or "while you stand") or "while you run", P and { P.square }, "+speed")
	local sc = W.key(bind("+kh2sora_shortcut"))
	if env.magic and env.spell and (P or sc) then
		c.cells[#c.cells + 1] = { title = "Magic at once", sub = env.spell .. ". Other buttons, other spells", keys = P and { P.l1, P[FACE[env.spell_at]] } or { sc, "key:" .. env.spell_at } }
	elseif not P then
		add(true, "Settings and more", "Utilities > GMODHearts", nil, "+menu")
	end
	return c
end

local function yours(env, P, bind)
	local c = { title = "Make it yours", sub = "Every option has a search and a short help.", cells = {} }
	local function add(keys, title, sub) c.cells[#c.cells + 1] = { keys = keys, title = title, sub = sub } end
	local menu = W.key(bind("+menu"))
	local function own(command, title, sub, there, button) -- on the keyboard: his own key for it, else the page in the spawn menu
		local k = W.key(bind(command))
		if k then add({ k }, title, sub) else add({ menu }, title .. ": " .. there, button) end
	end
	local what = some(env.menu, "look of the command menu", env.music, "music", true, "camera", env.roxas, "Sora or Roxas", env.costumes, "costumes")
	local words = list(what, ", ")
	if P and env.engine then
		add({ P.l1, P.create }, ("Settings: hold %s, press %s"):format(P.l1, P.create), words)
	elseif P then
		add({ P.options }, "Settings: hold it", words)
	else
		own("kh2sora_settings", "Settings", words, "Utilities > GMODHearts", "the button Open GMODHearts settings")
	end
	if env.abil then
		local moves = "switch your moves on and off"
		if P and env.engine then
			add({ P.l1, P.create }, "Abilities: in the settings", "page Abilities, items and magic: " .. moves)
		elseif P then
			add({ P.options }, "Abilities: press it once", moves)
		else
			own("kh2sora_abilities", "Abilities", moves, "on the same page", "the button Choose your abilities")
		end
	end
	if env.items or env.blades then
		local title = list(some(env.items, "Items", env.blades, "Keyblades"), " and ")
		local sub = env.blades and (env.blades_locked and "the host gives everyone the same Keyblade" or env.blades .. " Keyblades, each with its own strength") or "what you carry with you"
		if P then add({ P.create }, title, sub) else own("kh2sora_items_menu", title, sub, "there too", env.items and "the button Choose your items" or "the list Keyblade") end
	end
	return c
end

local function try(env, P, bind)
	local c = { title = "What to try first", tiles = {}, foot = 'See this again: settings, page Sora, "Show the welcome".' }
	if env.enemies then c.note = "New enemies: Heartless and Nobodies. Settings, page Boss battles." end
	local function add(pic, title, text) if #c.tiles < 3 then c.tiles[#c.tiles + 1] = { pic = pic, title = title, text = text } end end
	local key = bind("kh2sora_drive_menu")
	local drive = env.menu and "choose Drive in the command menu." or P and "open the Drive list with D-pad Up." or key and "press " .. key:upper() .. " for the Drive list."
	if env.drive and drive then
		add("form", "A Drive Form", (env.drive_full and "Your Drive gauge is always full: " or "Hit enemies and pick up Drive orbs. Then ") .. drive)
	end
	if #env.bosses > 0 then
		local who = list(env.bosses, " or ")
		add("boss", "A boss", env.boss_may and who .. ": settings, page Boss battles." .. (env.friends and " Bring friends!" or "")
			or "An admin can call " .. who .. ". Stand near, and you fight too.")
	end
	if env.town then
		add("town", "Twilight Town", env.town == "here" and "You are in it!" .. (env.tram and " Look for the tram in Tram Common, and hop on." or "")
			or "Start a game on the map gm_twilight_town" .. (env.tram and " and ride the tram." or "."))
	end
	if env.board then add("board", "The skateboard", "Settings, page Sora, Skateboard: Get on. It rides on every map.") end
	if env.npcs then add("enemy", "An enemy", "Open the spawn menu, go to NPCs and choose a Zombie.") end
	if #c.tiles == 0 then -- never an empty card
		if env.attack then add("boss", "A combo", "Attack three times in a row, then try it in the air.") else add("form", "A high jump", "Hold the jump button.") end
	end
	return c
end

function W.cards(env)
	local P, bind = PAD[env.dev], env.bind
	return { controls(env, P, bind), yours(env, P, bind), try(env, P, bind) }
end

-- ---------------------------------------------------------------- presses
function W.new() return { card = 1, skip = 0, hint = 0 } end
function W.tap(st) st.skip, st.hint = 0, W.HINT end
function W.hinted(st) return st.hint > 0 end
function W.skip(st, down, dt)
	if down then
		st.skip = math.min(1, st.skip + math.min(dt, 0.8 * W.SKIP) / W.SKIP) -- (a long frame alone is no holding)
	elseif st.skip > 0 then
		W.tap(st)
	else
		st.hint = math.max(0, st.hint - dt)
	end
	return st.skip >= 1
end
function W.route(st, cards, ev)
	local n, pick = st.card, cards[st.card].pick
	if ev.skip then return { close = "skip", sound = "cancel" } end
	if pick and (ev.pick or ev.left or ev.right) then
		local to = ev.pick or ev.right and "west" or "jp"
		return to ~= pick.on and { layout = to, sound = "cursor" } or {}
	end
	if ev.confirm and n == #cards then return { close = "done", sound = "decide" } end
	local to = ev.go or (ev.confirm or ev.next or ev.right) and n + 1 or (ev.prev or ev.left) and n - 1 or n
	to = math.max(1, math.min(#cards, to))
	if to == n then return {} end
	st.card = to
	return { sound = "page" }
end

return W
