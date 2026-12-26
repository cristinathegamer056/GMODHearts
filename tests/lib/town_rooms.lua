-- Made-up rooms in the form of gen/town_<key>.lua (builder/town/bake.py), for the tests of the town: round numbers of ours, nothing of KH2.
--   R.new() -> room   room:quad(kind, x,y,z x 4)   room:floor(x0,y0,x1,y1,z)   room:box(x0,y0,x1,y1,z0,z1[, kind])   room:ring(x0,y0,x1,y1,z0,z1)
--   room:entry(x,y,z)   room.t = the table
local R = {}
R.__index = R

function R.new() return setmetatable({ t = { v = 1, key = "test", body = {}, attack = {}, camera = {}, light = {}, entries = {}, exits = {} } }, R) end

function R:quad(kind, ...)
	self.t.body[#self.t.body + 1] = { kind, ... }
	return self
end

function R:floor(x0, y0, x1, y1, z) return self:quad("g", x0, y0, z, x1, y0, z, x1, y1, z, x0, y1, z) end

local function side(self, kind, ax, ay, bx, by, z0, z1) return self:quad(kind, ax, ay, z0, bx, by, z0, bx, by, z1, ax, ay, z1) end

function R:box(x0, y0, x1, y1, z0, z1, kind) -- a body: four sides that look out, and its top
	kind = kind or "w"
	side(self, kind, x0, y0, x1, y0, z0, z1); side(self, kind, x1, y0, x1, y1, z0, z1)
	side(self, kind, x1, y1, x0, y1, z0, z1); side(self, kind, x0, y1, x0, y0, z0, z1)
	return self:floor(x0, y0, x1, y1, z1)
end

function R:ring(x0, y0, x1, y1, z0, z1) -- four walls that look in
	side(self, "w", x1, y0, x0, y0, z0, z1); side(self, "w", x1, y1, x1, y0, z0, z1)
	side(self, "w", x0, y1, x1, y1, z0, z1)
	return side(self, "w", x0, y0, x0, y1, z0, z1)
end

function R:entry(x, y, z)
	self.t.entries[#self.t.entries + 1] = { 0, x, y, z or 0, 0 }
	return self
end

return R
