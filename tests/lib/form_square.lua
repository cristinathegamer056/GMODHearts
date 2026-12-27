-- One Sora in a Drive Form on a flat floor, for tests/test_square_<form>.lua: Loco steps (2 GFR each) on fixtures/form_square_ref.lua
local Loco, Combo = require("kh2sora.core.loco"), require("kh2sora.core.combo")
local Forms, Abil = require("kh2sora.core.forms"), require("kh2sora.core.abil")
Combo.set_data(require("fixtures.combat_ref"))
for form, d in pairs(require("fixtures.form_square_ref")) do Combo.set_data(d, form) end
local M = {}
M.__index = M
function M.new(form, y)
	local o = setmetatable({ s = Loco.new(0), y = y or 0, form = form, opt = {} }, M)
	o.s.form = form
	if y then o.s.y = y end
	return o
end
-- keys: the step's own input over the standing one (a fresh table each step)
function M:step(keys)
	local i = { drive_on = true, form_lv = {}, form_limits = { [self.form] = Forms.limits(self.form, nil) }, formroot = true, connected = true, guard_on = true,
		roll_level = 0, combo_ctx = { targets = {} } }
	for k, v in pairs(self.opt) do i[k] = v end
	for k, v in pairs(keys or {}) do if v == "none" then i[k] = nil else i[k] = v end end
	local r = Loco.step(self.s, i, self.w)
	local y0 = self.y
	self.y = math.max(0, y0 + (r.air and r.move.y or 0))
	self.w = { on_ground = self.y <= 0, got_dz = self.y - y0, req_dz = r.air and r.move.y or 0 }
	return self
end
function M:to(gfr, keys) -- to that GFR of what is playing
	for _ = 1, 200 do
		if self.s.gfr >= gfr then return self end
		self:step(keys)
	end
	error("never at GFR " .. gfr .. " of " .. tostring(self.s.atk or self.s.mode))
end
function M:attack(keys) local k = { attack_pressed = true }; for a, b in pairs(keys or {}) do k[a] = b end; return self:step(k) end
function M:square(keys) local k = { roll_pressed = true }; for a, b in pairs(keys or {}) do k[a] = b end; return self:step(k) end
function M:jump() self:step({ jump_pressed = true, jump_down = true }); for _ = 1, 8 do self:step({ jump_down = true }) end; return self end
function M:wall(gfr) assert(Loco.wall(self.s)); self:step({ connected = "none" }); return self:to(gfr, { connected = "none" }) end -- his swing met a wall
function M:blow(gfr) self:step({ hit = { react = 11, ks1 = 20, ks2 = 60, dir = { x = 0, z = -1 } } }); return self:to(gfr) end
M.master = Abil.limits({ combomaster = 1 })
return M
