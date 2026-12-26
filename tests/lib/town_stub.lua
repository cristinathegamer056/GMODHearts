-- sh_town.lua, sv_town.lua and entities/kh2sora_town.lua under GMod stubs, on the made-up room of lib/town_room.lua.
--   local W = require("lib.town_stub").new{ server = bool, map = name, cv = { kh2sora_feature_town = "1" }, disk = { [rel] = Lua text }, net = other.net }
--     one realm; net = what the server has told all clients (Global2): give a client the server's. disk = this PC's own build ; nothing: the room as tt04.
--     disk = {} : no build. start = false: InitPostEntity has not run yet
--   W.use()                 makes this realm the global one again (after another new or use)
--   W.set(cvar, value)      with its callbacks ; W.command(name, ply, ..) ; W.run(hook, ..) -> the first answer
--   W.tick(n)               n ticks: timers, the Tick hook, then what was removed goes (as in GMod: Remove() counts at the end of the tick)
--   W.cleanup()             "Clean up everything": all entities go at once, then PostCleanupMap
--   W.player{ x, y, z, .. } -> ply      ply.on = what he stands on (nil: he is in the air) ; W.spawn(ply) = a new life at the map's own start
--     ply.has = what his PC says he has (kh2sora_town_has; nothing given: the server's own grounds, of every day, false: not heard yet, "none") ; ply.bot ; ply.rules = how often
--     CollisionRulesChanged was called ; ply.nw2 = his networked values: give the client's copy of him the same table
--   W.told = chat lines { key = line } ; W.ran = { { command, value }, .. } (RunConsoleCommand; a setting of ours gets the value)
--   W.pieces() -> the town's entities that are there ; W.mirror(server's W) -> the client's copies of them, built as far as they can be
--   all = true: every file of the town that autorun/kh2sora_init.lua loads in this realm, in its order (W.files), with a screen (lib/town_screen.lua: W.screen)
--   most = faces to a piece (25) ; areas = { row, .. } the rows of Town.AREAS behind the Sandlot's (its real ones do not count)
--   W.sent = net messages { name, to = ply | nil (from a server: to all), .. its numbers } that went out ; W.receive(name, ply, ..) one that comes in
--   W.nomesh = true | fn(piece): GMod does not make it solid
--   W.thing{ x, y, z, half, tall, class, npc, frozen, vehicle, mt, solid } -> a prop (or an NPC), its place its foot ; W.day(ply, value) = the menu's command ; W.fight(bool) a boss fight
--   W.kept = what was to be remembered { ply, cvar, value } ; W.said = { { ply, line }, .. } to one player
--   W.word(e, hid)          the server's word about how a player / thing is drawn comes in: all its effects are the server's then, what this PC had added is lost (fx = those it had added)
--   W.tie(a, b)             a weld between two things (constraint.GetAllConstrainedEntities knows it, as GMod's own)
--   W.move(ply, at) -> places     one command of his at the time W.now: the hooks SetupMove and FinishMove, with his place in between (at = where his own step takes him: fn(v) | nil)
--   W.trams() -> the trams that stand (entities/kh2sora_towntram.lua); W.pieces() has only the ground's
--   W.has(pattern) -> a log line | nil ; W.count(event) -> hooks ; W.reads = files read ; W.logs, W.bodies (things that stand in a place: { x, y, z })
local Room = require("lib.town_room")
local GenLoad = require("kh2sora.core.genload")
local S = {}

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
S.V = V
function VM:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, k) return V(a.x * k, a.y * k, a.z * k) end
VM.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
function VM:DistToSqr(b) local d = self - b return d.x * d.x + d.y * d.y + d.z * d.z end
function VM:Distance(b) return math.sqrt(self:DistToSqr(b)) end

local ENUMS = { MOVETYPE_NONE = 0, MOVETYPE_WALK = 2, MOVETYPE_NOCLIP = 8, MOVETYPE_OBSERVER = 9, SOLID_VPHYSICS = 6, COLLISION_GROUP_NONE = 0, TRANSMIT_ALWAYS = 0,
	RENDERGROUP_BOTH = 9, RENDERGROUP_OPAQUE = 7, MASK_NPCSOLID = 4, OBS_MODE_NONE = 0, MASK_PLAYERSOLID = 1, MASK_SOLID_BRUSHONLY = 2, MASK_SOLID = 3, SOLID_BSP = 1, FCVAR_REPLICATED = 0, FCVAR_NONE = 0 }
local ADDON = "addon/kh2sora/lua/"
ENUMS.EF_ITEM_BLINK, ENUMS.EF_NORECEIVESHADOW = 256, 64
local function effects(e)
	e.fx = {}
	function e:AddEffects(b) self.fx[b] = true end
	function e:RemoveEffects(b) self.fx[b] = nil end
	function e:IsEffectActive(b) return self.fx[b] == true end
end

-- what the loader includes of the town in a realm, in its order
function S.files(server)
	local f = assert(io.open(ADDON .. "autorun/kh2sora_init.lua", "rb"))
	local src = "\n" .. f:read("*a"):gsub("\r", "")
	f:close()
	local out = {}
	for line in src:gmatch("[^\n]+") do
		local tab, p = line:match('^(%s*)include%("(kh2sora/[%w_]+%.lua)"%)')
		if p and (p:find("town", 1, true) or p:find("mapask", 1, true)) then
			local realm = p:match("/(%a%a)_")
			assert((realm == "sh") == (tab == ""), p .. " is included in the wrong block")
			if realm == "sh" or realm == (server and "sv" or "cl") then out[#out + 1] = p end
		end
	end
	return out
end

function S.new(o)
	o = o or {}
	local W = { server = o.server ~= false, map = o.map or "gm_twilight_town", net = o.net or {}, logs = {}, told = {}, ran = {}, hooks = {}, cbs = {}, cmds = {}, ents = {}, players = {}, timers = {},
		bodies = {}, asked = {}, reads = 0, now = 10, cv = { kh2sora_feature_town = "1", kh2sora_town_day = "0", kh2sora_town_glow = "0", kh2sora_debug_tools = "0" }, things = {}, kept = {}, said = {} }
	for k, v in pairs(o.cv or {}) do W.cv[k] = v end
	W.disk = o.disk or { ["kh2sora/gen/town_tt04.lua"] = Room.text(Room.room()) }
	W.KH2Sora = { Log = function(f, ...) W.logs[#W.logs + 1] = string.format(f, ...) end, Reset = function(p, why) p.resets[#p.resets + 1] = why end,
		TellOnce = function(k, l) W.told[k] = W.told[k] or l end,
		HostKeep = function(p, n, v) W.kept[#W.kept + 1] = { p, n, v } end, Say = function(p, line) W.said[#W.said + 1] = { p, line } end,
		AskLog = function(_, ...) KH2Sora.Log(...) end,
		HostOrAdmin = function(p) return p == nil or p.host == true or p.admin == true end, DuelOpp = function(p) return p.foe end }

	local function valid(e) return e ~= nil and e ~= false and not e.removed end
	local function height(e) return e.GetOrigin and e:GetOrigin().z or e.pos.z end -- (the hidden arena's floor stands where it is)
	-- a hull with its place at v stands in a tram: its box where it is now, turned (0.01: feet on its roof do not)
	local function within(e, v, lo, hi)
		local a = math.rad(e.ang and e.ang.y or 0)
		local c, n = math.cos(a), math.sin(a)
		local dx, dy, half = v.x + (lo.x + hi.x) / 2 - e.pos.x, v.y + (lo.y + hi.y) / 2 - e.pos.y, (hi.x - lo.x) / 2 * (math.abs(c) + math.abs(n))
		local x, y = c * dx + n * dy, c * dy - n * dx
		return x > e.lo.x - half and x < e.hi.x + half and y > e.lo.y - half and y < e.hi.y + half and v.z + lo.z < e.pos.z + e.hi.z - 0.01 and v.z + hi.z > e.pos.z + e.lo.z + 0.01
	end
	local function meetsTram(e, t) -- -> a trace that hits | nil
		if not valid(e) or e.going or not e.kh2sora_towntram or not e.built or not e:IsSolid() then return nil end
		if within(e, t.start, t.mins, t.maxs) then return { StartSolid = true, Hit = true, Fraction = 0, HitPos = t.start, Entity = e } end
		local d, last = t.endpos - t.start, t.start
		for i = 1, 16 do
			local v = t.start + d * (i / 16)
			if within(e, v, t.mins, t.maxs) then return { StartSolid = false, Hit = true, Fraction = (i - 1) / 16, HitPos = last, Entity = e } end
			last = v
		end
	end
	local function read(rel) W.reads = W.reads + 1 return W.disk[rel] end
	local G = {
		SERVER = W.server, CLIENT = not W.server, KH2Sora = W.KH2Sora, Vector = V, IsValid = valid, AddCSLuaFile = function() end,
		Angle = function(p, y, r) return { p = p, y = y, r = r } end,
		CurTime = function() return W.now end, SysTime = function() return W.now end,
		include = function(p)
			local m = assert(loadfile(ADDON .. p))()
			if p == "kh2sora/core/town.lua" then for i = #m.AREAS, 2, -1 do m.AREAS[i] = nil end for _, row in ipairs(o.areas or {}) do m.AREAS[#m.AREAS + 1] = row end m.DOORS = o.doors or {} end
			return m
		end,
		GetConVar = function(n)
			if W.cv[n] == nil then return nil end
			return { GetBool = function() return tonumber(W.cv[n]) ~= 0 end, GetInt = function() return tonumber(W.cv[n]) end, GetString = function() return W.cv[n] end, SetString = function(_, v) W.set(n, v) end }
		end,
		CreateClientConVar = function(n, d, saved, userinfo)
			assert(n == "kh2sora_town_has" and d == "" and saved == false and userinfo == true or (n == "kh2sora_town_shadows" or n == "kh2sora_town_glow" or n == "kh2sora_town_effects" or n == "kh2sora_town_names") and d == "1" and saved == true and userinfo == false or (n == "kh2sora_test_town_cull" or n == "kh2sora_test_town_far") and d == "0" and saved == false, "the town makes no other setting: " .. n)
			if n == "kh2sora_town_names" then d = "0" end -- (a line on the screen that no other test asks for: whoever tests it says cv = { kh2sora_town_names = "1" })
			if W.cv[n] == nil then W.cv[n] = d end
			return GetConVar(n)
		end,
		gui = { IsGameUIVisible = function() return false end }, FrameTime = function() return RealFrameTime() end,
		RunConsoleCommand = function(n, v) W.ran[#W.ran + 1] = { n, v } if W.cv[n] ~= nil then W.cv[n] = v end end,
		LocalPlayer = function() return W.players[1] end,
		cvars = { AddChangeCallback = function(n, fn) W.cbs[n] = W.cbs[n] or {} table.insert(W.cbs[n], fn) end },
		GetGlobal2String = function(k, d) return W.net[k] or d end, SetGlobal2String = function(k, v) W.net[k] = v end,
		MOVETYPE_VPHYSICS = 6,
		concommand = { Add = function(n, fn) W.cmds[n] = fn end },
		hook = { Add = function(ev, id, fn) W.hooks[ev] = W.hooks[ev] or {} W.hooks[ev][id] = fn end,
			Remove = function(ev, id) if W.hooks[ev] then W.hooks[ev][id] = nil end end },
		timer = { Simple = function(_, fn) W.timers[#W.timers + 1] = fn end },
		game = { GetMap = function() return W.map end, SinglePlayer = function() return o.single == true end, IsDedicated = function() return o.dedicated == true end,
			MaxPlayers = function() return o.max or 8 end },
		player = { GetAll = function() local out = {} for i, p in ipairs(W.players) do out[i] = p end return out end },
		util = {
			TraceHull = function(t) -- (only the things and bodies in W.bodies and the players)
				if t.whitelist then -- only the pieces it names: one flat floor at the area's height
					local top
					for _, e in ipairs(t.filter) do
						local tr = meetsTram(e, t)
						if tr then return tr end
						if valid(e) and not e.kh2sora_towntram and not e.going and e:IsSolid() then top = height(e) end
					end
					if not top then return { StartSolid = false, Hit = false, Fraction = 1, HitPos = t.endpos } end
					if t.start.z < top and t.start.z + t.maxs.z > top then return { StartSolid = true, Hit = true, Fraction = 0, HitPos = t.start } end
					local hit = t.start.z >= top and t.endpos.z < top
					return { StartSolid = false, Hit = hit, Fraction = hit and 0.5 or 1, HitPos = hit and V(t.endpos.x, t.endpos.y, top) or t.endpos }
				end
				local function let(e)
					if type(t.filter) == "function" then return t.filter(e) end
					if type(t.filter) == "table" and not t.filter.pos then for _, x in ipairs(t.filter) do if x == e then return false end end return true end
					return e ~= t.filter
				end
				local brush = t.mask == ENUMS.MASK_SOLID_BRUSHONLY -- (that one meets no thing, no player and no solid of ours made from a mesh)
				for _, e in ipairs(brush and {} or W.ents) do -- (the ground: solid at its height for who is not let through)
					local tr = let(e) and meetsTram(e, t)
					if tr then return tr end
					if valid(e) and not e.kh2sora_towntram and e:IsSolid() and let(e) then
						local top = height(e)
						if t.start.z < top and t.start.z + t.maxs.z > top then return { StartSolid = true, Hit = true, Fraction = 0, HitPos = t.start } end
					end
				end
				local function meets(p) return math.abs(p.x - t.start.x) < 32 and math.abs(p.y - t.start.y) < 32 and p.z < t.start.z + t.maxs.z and p.z + 72 > t.start.z end
				for _, b in ipairs(W.bodies) do if meets(b) then return { StartSolid = true, Hit = true, Fraction = 0, HitPos = t.start } end end
				for _, p in ipairs(brush and {} or W.players) do if let(p) and p.alive and meets(p.pos) then return { StartSolid = true, Hit = true, Fraction = 0, HitPos = t.start } end end
				for _, e in ipairs(brush and {} or W.things) do
					local r = 16 + e.half
					if let(e) and not e.removed and math.abs(e.pos.x - t.start.x) < r and math.abs(e.pos.y - t.start.y) < r and e.pos.z < t.start.z + t.maxs.z and e.pos.z + e.tall > t.start.z then return { StartSolid = true, Hit = true, Fraction = 0, HitPos = t.start } end
				end
				return { StartSolid = false, Hit = false, Fraction = 1, HitPos = t.endpos }
			end,
			TraceLine = function(t) -- (the second question, sh_mapask.lua: only for the pieces it names)
				W.asked[#W.asked + 1] = t.whitelist and #t.filter or 0
				return { Hit = true, StartSolid = false, HitPos = V(t.start.x, t.start.y, o.floor or 0), Fraction = t.whitelist and 0.25 or 0.5, Entity = t.whitelist and t.filter[1] or nil }
			end,
		},
	}
	G.engine = { TickInterval = function() return 1 / 64 end }
	W.sent, W.receivers = {}, {}
	local out, inbox
	local function sent(to) out.to, W.sent[#W.sent + 1] = to, out end
	G.util.AddNetworkString = function() assert(W.server) end
	G.net = { Start = function(n) out = { name = n } end, WriteUInt = function(v, bits) assert(v >= 0 and v < 2 ^ bits) if bits < 32 then out[#out + 1] = v end end,
		Send = function(p) assert(W.server) sent(p) end, Broadcast = function() assert(W.server) sent() end, SendToServer = function() assert(not W.server) sent() end, Receive = function(n, fn) W.receivers[n] = fn end,
		ReadUInt = function() return table.remove(inbox, 1) end }
	function W.receive(n, ply, ...) inbox = { ... } W.receivers[n](0, ply) end
	W.ties = {}
	function W.tie(a, b) W.ties[#W.ties + 1] = { a, b } end
	G.constraint = { GetAllConstrainedEntities = function(e, got)
		got = got or {}
		if got[e] then return end
		got[e] = e
		for _, t in ipairs(W.ties) do
			if valid(t[1]) and valid(t[2]) and (t[1] == e or t[2] == e) then for _, o2 in ipairs(t) do G.constraint.GetAllConstrainedEntities(o2, got) end end
		end
		return got
	end }
	W.KH2Sora.GenLoad = GenLoad.new({
		realm = W.server and "server" or "client", read_own = read, lua_exists = function(rel) return W.server and W.disk[rel] ~= nil end,
		include = function(rel) return assert(loadstring(read(rel)))() end,
		compile = function(src, rel) local fn = loadstring(src, rel) return fn and setfenv(fn, {}) end,
		ownbuild = function() return true end, server_mode = function() return "own" end, server_hash = function(rel) return W.net[rel] end,
		publish = function(rel, h) W.net[rel] = h end, log = function(...) W.KH2Sora.Log(...) end, local_lua = function() return false end,
	})

	local classes = {}
	local small = require("ffi").new("float[1]") -- (a networked number has 32 bits)
	local function create(name)
		local class = assert(classes[name], "a made-up world knows only the town's ground and its tram")
		local e = { nw = {}, class = name, pos = V(), clock = 0 }
		for k, f in pairs(class) do e[k] = f end
		function e:NetworkVar(kind, _, n)
			self.nw[n] = ({ Int = 0, Float = 0, String = "", Vector = V() })[kind]
			self["Set" .. n] = function(s, v)
				if kind == "Float" then small[0] = v v = tonumber(small[0]) end
				s.nw[n] = v
			end
			self["Get" .. n] = function(s) -- (a new Vector each time, as the engine)
				local v = s.nw[n]
				return kind == "Vector" and V(v.x, v.y, v.z) or v
			end
		end
		function e:GetClass() return self.class end
		function e:GetModel() return nil end
		function e:IsPlayer() return false end
		function e:IsNPC() return false end
		function e:GetParent() return nil end
		function e:GetPos() return self.pos end
		function e:SetPos(p) self.pos = p end
		function e:SetAngles(a) self.ang = a end
		function e:GetAngles() return self.ang end
		function e:IsMarkedForDeletion() return self.going == true end
		function e:Remove() self.going = true end
		function e:Spawn() if self.Initialize then self:Initialize() end end
		function e:PhysicsFromMesh(v, material)
			assert(#v % 3 == 0 and #v > 0)
			self.mesh, self.material = v, material
			if type(W.nomesh) == "function" and W.nomesh(self) or W.nomesh == true then self.phys = nil return false end
			local owner = self
			self.phys = { pos = self.pos, moves = true, GetPos = function(s) return s.pos end, SetPos = function(s, p) s.pos = p end, Sleep = function() end,
				EnableMotion = function(s, b) s.moves = b end, SetMaterial = function() error("4101: never on ground of ours " .. tostring(owner)) end }
			return true
		end
		function e:GetPhysicsObject() return self.phys end
		function e:SetModel() error("never a model on the ground: with a brush model every hull falls through") end
		for _, n in ipairs({ "MoveType", "Solid", "CollisionGroup" }) do e["Set" .. n] = function(s, v) s["is" .. n] = v end end
		function e:SetNotSolid(b) self.notSolid = b end
		function e:IsSolid() return self.isSolid ~= nil and not self.notSolid end
		function e:SetNoDraw(b) self.noDraw = b end
		function e:GetNoDraw() return self.noDraw == true end
		function e:SetCustomCollisionCheck(b) self.check = b end
		function e:EnableCustomCollisions(b) self.custom = b end
		function e:SetCollisionBounds(a, b) self.lo, self.hi = a, b end
		function e:SetRenderBounds(a, b) self.rlo, self.rhi = a, b end
		function e:DrawShadow(b) self.shadow = b end
		function e:NextThink(t) self.next = t end
		function e:SetNextClientThink(t) self.next = t end
		e:SetupDataTables()
		W.ents[#W.ents + 1] = e
		return e
	end
	G.ents = { Create = create, GetAll = function()
		local out = {}
		for _, list in ipairs({ W.players, W.things, W.ents }) do for _, e in ipairs(list) do if not e.removed then out[#out + 1] = e end end end
		return out
	end, FindInBox = function(a, b)
		local out = {}
		for _, list in ipairs({ W.players, W.things, W.ents }) do
			for _, e in ipairs(list) do local p = e.pos if not e.removed and p.x > a.x and p.x < b.x and p.y > a.y and p.y < b.y and p.z > a.z and p.z < b.z then out[#out + 1] = e end end
		end
		return out
	end, FindByClass = function(c)
		local out = {}
		for _, e in ipairs(W.ents) do if valid(e) and e.class == c then out[#out + 1] = e end end
		return out
	end }

	if o.all then W.screen = require("lib.town_screen")(W, G, V) end
	function W.use()
		for k, v in pairs(ENUMS) do _G[k] = v end
		for k, v in pairs(G) do _G[k] = v end
		return W
	end
	function W.run(ev, ...)
		for _, fn in pairs(W.hooks[ev] or {}) do
			local r = fn(...)
			if r ~= nil then return r end
		end
	end
	function W.count(ev)
		local n = 0
		for k, list in pairs(W.hooks) do if not ev or k == ev then for _ in pairs(list) do n = n + 1 end end end
		return n
	end
	local function flush()
		for i = #W.ents, 1, -1 do
			local e = W.ents[i]
			if e.going or e.removed then
				if e.OnRemove and not e.removed then e:OnRemove() end
				e.removed = true
				table.remove(W.ents, i)
			end
		end
	end
	function W.tick(n)
		for _ = 1, n or 1 do
			W.now = W.now + 1 / 64
			local list = W.timers
			W.timers = {}
			for _, fn in ipairs(list) do fn() end
			W.run("Tick")
			flush()
		end
	end
	function W.set(n, v)
		W.cv[n] = v
		for _, fn in ipairs(W.cbs[n] or {}) do fn(n, nil, v) end
	end
	function W.command(n, ply, ...) W.cmds[n](ply, n, { ... }) end
	function W.cleanup()
		for _, e in ipairs(W.ents) do if e.OnRemove then e:OnRemove() end e.removed = true end
		W.ents = {}
		W.run("PostCleanupMap")
	end
	function W.pieces()
		local out = {}
		for _, e in ipairs(W.ents) do if not e.removed and not e.going and e.class == "kh2sora_town" then out[#out + 1] = e end end
		return out
	end
	function W.trams()
		local out = {}
		for _, e in ipairs(W.ents) do if not e.removed and not e.going and e.class == "kh2sora_towntram" then out[#out + 1] = e end end
		return out
	end
	function W.move(p, at)
		local mv = { GetOrigin = function() return p.pos end, SetOrigin = function(_, v) p.pos = v end }
		W.run("SetupMove", p, mv)
		if at then p.pos = at(p.pos) end
		W.run("FinishMove", p, mv)
		return p.pos
	end
	function W.mirror(other)
		local out = {}
		local all = other.pieces()
		for _, e in ipairs(other.trams()) do all[#all + 1] = e end
		for i, e in ipairs(all) do
			local c = create(e.class)
			for k, v in pairs(e.nw) do c.nw[k] = v end
			c.pos = e.pos
			c:Spawn()
			c:Think()
			out[i] = c
		end
		return out
	end
	function W.player(p)
		p = p or {}
		p.pos, p.alive, p.mt, p.resets, p.id = V(p.x, p.y, p.z), p.alive ~= false, p.mt or ENUMS.MOVETYPE_WALK, {}, #W.players + 1
		p.vel, p.obs = V(0, 0, -900), 0
		function p:GetClass() return "player" end
		function p:IsPlayer() return true end
		function p:Alive() return self.alive end
		function p:GetPos() return self.pos end
		function p:SetPos(v) self.pos = v self.moved = (self.moved or 0) + 1 end
		function p:OBBMins() return V(-16, -16, 0) end
		function p:OBBMaxs() return V(16, 16, self.duck and 36 or 72) end
		function p:EyeAngles() local y = self.yaw or 0 return { p = 0, y = y, r = 0, Forward = function() return V(math.cos(math.rad(y)), math.sin(math.rad(y)), 0) end } end
		function p:EyePos() return self.pos + V(0, 0, 64) end
		function p:Crouching() return self.duck == true end
		function p:GetHull() return V(-16, -16, 0), V(16, 16, 72) end
		function p:GetHullDuck() return V(-16, -16, 0), V(16, 16, 36) end
		function p:SetEyeAngles(a) self.eye = a self.yaw = a.y end
		function p:SetLocalVelocity(v) self.vel = v end
		function p:GetMoveType() return self.car == true and ENUMS.MOVETYPE_NOCLIP or self.mt end -- (as the engine: seated = NOCLIP)
		function p:GetObserverMode() return self.obs end
		function p:InVehicle() return self.car == true end
		function p:ExitVehicle() self.car = false end
		function p:OnGround() return self.on ~= nil end
		function p:GetGroundEntity() return self.on end
		function p:EntIndex() return self.id end
		p.nw2, p.rules = p.nw2 or {}, 0
		function p:IsBot() return self.bot == true end
		function p:GetInfo(n)
			assert(n == "kh2sora_town_has")
			if self.bot or self.has == false then return "" end
			if self.has then return self.has end
			local all = {}
			local keys = { "tt04", "tt05" }
			for _, row in ipairs(o.areas or {}) do for _, k in ipairs(row.days) do keys[#keys + 1] = k end end
			for _, k in ipairs(keys) do local h = W.net["kh2sora/gen/town_" .. k .. ".lua"] if h and h ~= "-" then all[#all + 1] = k .. ":" .. h end end
			return table.concat(all, " ")
		end
		function p:SetNW2Bool(n, b) self.nw2[n] = b end
		function p:GetNW2Var(n) return self.nw2[n] end
		function p:GetNW2Bool(n, d) if self.nw2[n] == nil then return d end return self.nw2[n] end
		function p:SetCustomCollisionCheck(b) self.check = b end
		function p:CollisionRulesChanged() self.rules = self.rules + 1 end
		function p:IsListenServerHost() return self.host == true end
		function p:Freeze(b) self.frozen = b end
		function p:IsFrozen() return self.frozen == true end
		function p:SetNoDraw(b) self.hid = b end
		function p:GetNoDraw() return self.hid == true end
		function p:GetModel() return "sora.mdl" end
		function p:GetParent() return nil end
		function p:GetEyeTrace() return { Entity = self.sees } end
		effects(p)
		W.players[#W.players + 1] = p
		return p
	end
	function W.thing(p)
		p.pos, p.half, p.tall, p.wakes = V(p.x, p.y, p.z), p.half or 10, p.tall or 20, 0
		local phys = { IsValid = function() return true end, IsMotionEnabled = function() return not p.frozen end, Wake = function() p.wakes = p.wakes + 1 end,
			GetPos = function() return p.pos end, SetPos = function(_, v) p.pos = v end, GetVelocity = function() return p.flies or V() end, SetVelocity = function(_, v) p.flies = v end,
			GetAngles = function() return { y = p.turned or 0, RotateAroundAxis = function(a, _, d) a.y = a.y + d end } end, SetAngles = function(_, a) p.turned = a.y end }
		function p:GetPhysicsObjectCount() return 1 end
		function p:GetPhysicsObjectNum() return phys end
		function p:IsPlayerHolding() return self.held == true end
		function p:GetAngles() return { y = self.turned or 0 } end
		function p:SetAngles(a) self.turned = a.y end
		function p:GetClass() return self.class or "prop_physics" end
		function p:GetModel() return "a.mdl" end
		function p:IsPlayer() return false end
		function p:IsNPC() return self.npc == true end
		function p:IsNextBot() return false end
		function p:IsRagdoll() return false end
		function p:IsSolid() return self.solid ~= false end
		function p:SetNoDraw(b) self.hid, self.sets = b, (self.sets or 0) + 1 end
		function p:GetNoDraw() return self.hid == true end
		function p:GetParent() return self.parent end
		function p:GetMoveType() return self.mt or self.npc and 3 or 6 end
		function p:GetPos() return self.pos end
		function p:SetPos(v) self.pos = v self.moved = (self.moved or 0) + 1 end
		function p:WorldSpaceAABB() return V(self.pos.x - self.half, self.pos.y - self.half, self.pos.z), V(self.pos.x + self.half, self.pos.y + self.half, self.pos.z + self.tall) end
		function p:GetPhysicsObject() if self.solid ~= false then return phys end end
		effects(p)
		W.things[#W.things + 1] = p
		return p
	end
	function W.word(e, hid) e.hid, e.fx = hid, {} end
	function W.day(ply, v) W.command("kh2sora_set_town_day", ply, v) end
	function W.fight(b) W.net.kh2sora_boss_on = b and "1" or "" end
	function W.spawn(p)
		p.alive, p.on, p.pos, p.moved = true, nil, V(128, 0, -4), nil
		W.run("PlayerSpawn", p, false)
		return p
	end
	function W.has(pat) for _, l in ipairs(W.logs) do if l:find(pat) then return l end end end

	W.use()
	for _, name in ipairs({ "kh2sora_town", "kh2sora_towntram", "kh2sora_townarena" }) do
		_G.ENT = {}
		assert(loadfile(ADDON .. "entities/" .. name .. ".lua"))()
		classes[name] = _G.ENT
	end
	_G.ENT = nil
	W.files = { "kh2sora/sh_mapask.lua", "kh2sora/sh_town.lua", W.server and "kh2sora/sv_town.lua" or nil }
	if o.all then W.files = S.files(W.server) end
	if not W.server then -- cl_white.lua, the real one; its hook is there only while somebody asks, so that a test sees who is awake
		assert(loadfile(ADDON .. "kh2sora/cl_white.lua"))()
		local add, draw, asks = W.KH2Sora.WhiteAdd, W.hooks.PostDrawHUD.kh2sora_white, {}
		W.hooks.PostDrawHUD = nil
		W.KH2Sora.WhiteAdd = function(id, fn)
			add(id, fn)
			asks[id] = fn
			W.hooks.PostDrawHUD = next(asks) and { kh2sora_white = draw } or nil
		end
	end
	for _, f in ipairs(W.files) do assert(loadfile(ADDON .. f))() end
	W.KH2Sora.Town.MOST = o.most or 25 -- (the made-up room is small, and one piece alone would test little)
	W.reads0 = W.reads
	if W.server and o.start ~= false then
		W.run("InitPostEntity")
		W.tick()
	end
	return W
end

return S
