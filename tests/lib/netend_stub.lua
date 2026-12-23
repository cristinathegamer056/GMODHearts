-- A test's net stub with the spare bits of core/netend.lua taken off again: what is sent must end in them (an error otherwise), and the
-- stub under it sees the message without them. local net = require("lib.netend_stub")({ Start = .., WriteUInt = .., Send = .. })
return function(n)
	local uint, held = n.WriteUInt, false
	local function out() -- a 0 of 32 bits that something came after: the message's own
		if held then held = false; if uint then uint(0, 32) end end
	end
	n.WriteUInt = function(v, bits)
		out()
		if v == 0 and bits == 32 then held = true elseif uint then return uint(v, bits) end
	end
	for k, f in pairs(n) do
		if k:find("^Write") and k ~= "WriteUInt" then n[k] = function(...) out() return f(...) end end
		if k:find("^Send") or k == "Broadcast" then
			n[k] = function(...)
				if not held then error("a net message without its spare bits (core/netend.lua)", 2) end
				held = false
				return f(...)
			end
		end
		if k == "Start" then n[k] = function(...) held = false return f(...) end end
	end
	return n
end
