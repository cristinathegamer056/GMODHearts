-- tests/lib/move_harness.lua (magic1 work's file, the same content) with the items files on top: the real sh_move.lua, sh_items.lua
-- and, on the server, sv_items.lua when it is there.
--   H.realm({ server, cvars, state = "id:left,.." , hp }) -> r;  r:use(slot) one command with the slot's impulse;  r:run(n, c) -> all steps
--   r:player(name) -> another player of this realm (in r.all and r.near);  r.sent = the net messages { name, to, ... }
local M = require("lib.move_harness")
local Items = require("kh2sora.core.items")
local H = { ent = M.ent, IN = M.IN, Vector = M.Vector, Items = Items }

local function dress(p)
	p.GetNW2String = function(s, k, d) return s.nw2[k] or d end
	p.SteamID = function(s) return "STEAM_0:0:" .. s.index end
	p.IsSuperAdmin = function() return false end
	p.Team = function() return 1 end
	return p
end

function H.realm(o)
	local cv = { kh2sora_feature_items = 1, kh2sora_item_uses = 1, kh2sora_debug_items = 1, kh2sora_pvp = 0, kh2sora_feature_roll = 1, kh2sora_feature_guard = 1 }
	for k, v in pairs(o.cvars or {}) do cv[k] = v end
	local r = M.realm({ server = o.server, cvars = cv, gen = o.gen or {}, tick = o.tick })
	local env = r.env
	dress(r.ply)
	r.ply.health, r.ply.maxhealth = o.hp or 50, 100
	r.near, r.all, r.sent, r.recv, r.cmds = { r.ply }, { r.ply }, {}, {}, {}
	local cur
	local function put(v) cur[#cur + 1] = v end
	env.net = require("lib.netend_stub")({ Start = function(n) cur = { name = n } end, Receive = function(n, f) r.recv[n] = f end,
		WriteEntity = put, WriteUInt = put, WriteString = put, WriteBool = put, WriteFloat = put,
		SendPVS = function(p) cur.pvs = p r.sent[#r.sent + 1] = cur end, Send = function(p) cur.to = p r.sent[#r.sent + 1] = cur end,
		SendToServer = function() r.sent[#r.sent + 1] = cur end,
		ReadString = function() return r.msg end, ReadEntity = function() return r.msg[1] end, ReadUInt = function() return r.msg[2] end })
	env.ents.GetAll = function() return r.near end
	env.util.AddNetworkString = function() end
	env.concommand = { Add = function(n, f) r.cmds[n] = f end }
	env.include("kh2sora/sh_items.lua")
	if o.server and io.open("addon/kh2sora/lua/kh2sora/sv_items.lua") then env.include("kh2sora/sv_items.lua") end
	if o.state then
		r.ply.nw2.kh2sora_items = o.state
		r.ply.kh2sora_items = Items.decode_state(o.state)
	end
	function r:run(n, c)
		local out = {}
		for _ = 1, n do
			for _, s in ipairs(self:cmd(c)) do out[#out + 1] = s end
			if o.server then self:frame() end
		end
		return out
	end
	function r:use(slot, n) -- the press in one command, then n - 1 plain ones
		local out = self:run(1, { imp = Items.impulse_of(slot) })
		for _, s in ipairs(self:run((n or 4) - 1)) do out[#out + 1] = s end
		return out
	end
	function r:player(name)
		local p = dress(M.player(env, name))
		p.index, p.health, p.maxhealth = #self.all + 1, 100, 100
		self.all[#self.all + 1], self.near[#self.near + 1] = p, p
		return p
	end
	function r:logged(pat)
		local n, last = 0, nil
		for _, l in ipairs(self.logs) do if l:find(pat) then n, last = n + 1, l end end
		return n, last
	end
	return r
end

function H.find(steps, ev)
	local n, at = 0, nil
	for _, s in ipairs(steps) do if s.ev[ev] ~= nil then n, at = n + 1, at or s end end
	return n, at
end
return H
