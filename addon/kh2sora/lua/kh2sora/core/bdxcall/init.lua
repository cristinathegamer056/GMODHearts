-- Registry of KH2 engine-call implementations ("traps") for the BDX interpreter (core/bdxvm.lua).
-- Group files (core/bdxcall/<group>.lua) call BdxCall.register on require. Names come from BdxVM.CALLS (bdxcalls.lua).
-- Pure: no GMod globals. Under GMod: include("kh2sora/core/bdxcall/init.lua"); under LuaJIT: require("kh2sora.core.bdxcall").
local BdxVM
if include then BdxVM = include("kh2sora/core/bdxvm.lua") else BdxVM = require("kh2sora.core.bdxvm") end

local BdxCall = {}
local REG = {} -- REG[set][id] = { fn = f, tag = t, group = g }

-- tag: "EXE re:0x..." | "PUBLIC" | "GUESS" (a GUESS call logs "BDX guess <name>" once per fight)
function BdxCall.register(group, set, id, fn, tag)
	assert(type(fn) == "function", "bdxcall: fn missing for " .. tostring(set) .. "," .. tostring(id))
	assert(type(tag) == "string" and (tag == "GUESS" or tag == "PUBLIC" or tag:find("^EXE")),
		"bdxcall: bad tag for " .. tostring(set) .. "," .. tostring(id))
	REG[set] = REG[set] or {}
	REG[set][id] = { fn = fn, tag = tag, group = group }
end

function BdxCall.get(set, id) return REG[set] and REG[set][id] end

local function name_of(set, id)
	local d = BdxVM.CALLS[set] and BdxVM.CALLS[set][id]
	return d and d.name or "?"
end

-- calls[set][id] for BdxVM.new. Each fn gets (vm, args, ctx, th) (th = the calling context: tag, pc, base, stack), ctx = { boss =, world =, fight = }.
local logged = setmetatable({}, { __mode = "k" }) -- fight -> { [name] = true }; survives a rebuilt table
local function bind(calls, ctx, set, id, r)
	local fn = r.fn
	if r.tag ~= "GUESS" then return function(vm, args, th) return fn(vm, args, ctx, th) end end
	return function(vm, args, th)
		local key = ctx and ctx.fight and (ctx.fight.whole or ctx.fight) or calls -- (whole: several bodies, one fight, core/bosskin.lua)
		local seen = logged[key]
		if not seen then seen = {}; logged[key] = seen end
		local nm = name_of(set, id)
		if not seen[nm] then
			seen[nm] = true
			vm.log("BDX guess " .. nm)
		end
		return fn(vm, args, ctx, th)
	end
end
function BdxCall.table(ctx)
	local calls = {}
	for set, ids in pairs(REG) do
		calls[set] = {}
		for id, r in pairs(ids) do calls[set][id] = bind(calls, ctx, set, id, r) end
	end
	return calls
end
-- the same, but each fn is made when it is first asked for: a script uses some 70 of the hundreds, and every enemy has a table of its own (so pairs() does not find them all)
function BdxCall.lazy(ctx)
	local calls = {}
	for set, ids in pairs(REG) do
		calls[set] = setmetatable({}, { __index = function(t, id)
			local r = ids[id]
			if not r then return nil end
			local fn = bind(calls, ctx, set, id, r)
			t[id] = fn
			return fn
		end })
	end
	return calls
end

-- Distinct engine calls named in the script's code: {{set, id}, ...} sorted. Thread entries (trap_thread_start,
-- act-table callbacks) are not reachable by a static walk from the triggers, so this scans the whole code linearly
-- from the first trigger entry. Operands that are not in BdxVM.CALLS (data read as code) are skipped.
local function scan(prog)
	local first
	for _, a in pairs(prog.triggers) do if not first or a < first then first = a end end
	local out, seen = {}, {}
	local last = (#prog.code - 16) / 2 -- entries are 16-bit words counted from byte 16
	local e = first or last
	while e < last do
		local ins = BdxVM.decode(prog, e)
		if not ins then e = e + 1
		else
			if ins.name == "syscall" then
				local set, id = ins.args[1], ins.args[2]
				local k = set * 65536 + id
				if not seen[k] and BdxVM.CALLS[set] and BdxVM.CALLS[set][id] then
					seen[k] = true
					out[#out + 1] = { set, id }
				end
			end
			e = e + ins.size
		end
	end
	table.sort(out, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
	return out
end

-- "set,id name" for every call in the script's code that has no registered fn, sorted by (set, id).
function BdxCall.missing(prog)
	local out = {}
	for _, c in ipairs(scan(prog)) do
		if not BdxCall.get(c[1], c[2]) then out[#out + 1] = ("%d,%d %s"):format(c[1], c[2], name_of(c[1], c[2])) end
	end
	return out
end

-- Counts for tools: distinct calls the script uses, how many are registered, how many of those are GUESS.
function BdxCall.stats(prog)
	local total, done, guess = 0, 0, 0
	for _, c in ipairs(scan(prog)) do
		total = total + 1
		local r = BdxCall.get(c[1], c[2])
		if r then done = done + 1; if r.tag == "GUESS" then guess = guess + 1 end end
	end
	return total, done, guess
end

-- Test helper: forget every registration.
function BdxCall.reset() REG = {} end

return BdxCall
