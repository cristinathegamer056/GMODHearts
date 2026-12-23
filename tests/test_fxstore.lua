-- core/fxstore.lua: the kept smoothing is the same as a fresh one, and nothing else is ever taken for it; cl_fxstore.lua: read, else worked out and written
local check = require("lib.check")
local Store = require("kh2sora.core.fxstore")
local Flow = require("kh2sora.core.fxflow")

local function u16(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
local function crc(s) local h = 7 for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967291 end return ("%.0f"):format(h) end -- (as util.CRC: a text)
local rnd = 1
local function rand(n) rnd = (rnd * 16807) % 2147483647 return rnd % n end
-- particles that move, are born and die, in one to three batches of one texture (a group) and one of another; every step two frames long
local function element(seed, frames)
	rnd = seed
	local list, fr = {}, {}
	for i = 1, 6 do list[i] = { rand(400), rand(400), rand(400), rand(50), rand(50), 10 + rand(10), rand(200) } end
	for s = 1, math.ceil(frames / 2) do
		local bs = {}
		for j = 1, 1 + seed % 3 do
			local p, c = {}, {}
			for i = j, #list, 1 + seed % 3 do
				local q = list[i]
				for _, k in ipairs({ { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }) do
					p[#p + 1] = u16(q[1] + s * q[4]) .. u16(q[2] - s * q[5]) .. u16(q[3]) .. u16(k[1] * q[6]) .. u16(k[2] * q[6])
					c[#c + 1] = u16((k[1] + 1) * 32) .. u16((k[2] + 1) * 32) .. string.char(200, 100, 50, (q[7] + s * 5) % 256)
				end
			end
			bs[j] = { tex = "fx1", blend = 0, flags = 1, n = #p, p = table.concat(p), c = table.concat(c), q = { 1, 1, 1 / 1024 } }
		end
		if s % 4 == 0 then table.remove(list, 1 + rand(#list)) end
		if s % 3 == 0 then table.insert(list, 1 + rand(#list), { rand(400), rand(400), rand(400), rand(50), rand(50), 12, 90 }) end
		for _ = 1, 2 do
			local l = {}
			for j, b in ipairs(bs) do local o = {} for k, v in pairs(b) do o[k] = v end l[j] = o end
			fr[#fr + 1] = { batches = l }
		end
	end
	return { bone = 1, frames = fr, count = #fr, bytes = 1000 }
end
local function moving(E) local n, both = 0, 0 for _, f in ipairs(E.frames) do for _, b in ipairs(f.batches) do if b.tk then n = n + 1 end if type(b.j1) == "string" or type(b.j2) == "string" then both = both + 1 end end end return n, both end

check.run("written and read again: every field as a fresh one", function()
	local strings = 0
	for seed = 1, 24 do
		local A, B = element(seed, 30), element(seed, 30)
		local key = Store.key(A, crc)
		check.eq(Store.key(B, crc), key, "the same element, the same key")
		Flow.build(A)
		local n, s = moving(A)
		check.eq(n > 5, true); strings = strings + s
		check.eq(Store.key(A, crc), key, "its flow is not in the key")
		local text = assert(Store.write(A, key, crc))
		check.eq(Store.read(B, text, key, crc), true)
		check.eq(Store.same(A, B), true); check.eq(B.flow, true)
		local C = Store.bare(B)
		check.eq(moving(C), 0); check.eq(C.bytes, 1000); check.eq(moving(B), n, "the other one keeps its own")
		Flow.build(C); check.eq(Store.same(A, C), true)
	end
	check.eq(strings > 10, true, "with triangles that change places: " .. strings)
end)

check.run("another element, other rules, a damaged or a short text: not taken, and the element is as before", function()
	local A = element(5, 20)
	local key = Store.key(A, crc)
	Flow.build(A)
	local text = Store.write(A, key, crc)
	local function no(s, k, why)
		local B = element(5, 20)
		local ok, got = Store.read(B, s, k or key, crc)
		check.eq(ok, nil); if why then check.eq(got, why) end
		check.eq(moving(B), 0); check.eq(B.flow, nil); check.eq(B.bytes, 1000)
	end
	check.eq(Store.key(element(6, 20), crc) ~= key, true)
	local D = element(5, 20) D.frames[7].batches[1].flags = 0
	check.eq(Store.key(D, crc) ~= key, true, "one flag")
	no(text, key + 1, "old")
	local rules = Flow.RULES
	Flow.RULES = rules + 1; no(text, nil, "old"); Flow.RULES = rules
	for i = 1, #text, 7 do no(text:sub(1, i - 1) .. string.char((text:byte(i) + 1) % 256) .. text:sub(i + 1)) end
	for i = 0, #text - 1, 11 do no(text:sub(1, i), nil, "broken") end
	no(text .. "x", nil, "broken"); no("", nil, "broken"); no(nil, nil, "broken")
	-- a checksum that fits, but numbers that cannot be: no error, not taken
	local any = function() return "0" end
	local k0 = Store.key(element(5, 20), any)
	local t0 = Store.write(A, k0, any)
	local taken = 0
	for i = 19, #t0 do
		local B = element(5, 20)
		if Store.read(B, t0:sub(1, i - 1) .. "\255" .. t0:sub(i + 1), k0, any) then taken = taken + 1 else check.eq(moving(B), 0) end
	end
	check.eq(taken < #t0, true)
end)

check.run("frames that are gone (the boss's loader): neither written nor read", function()
	local A, B = element(4, 20), element(4, 20)
	local key = Store.key(A, crc)
	Flow.build(A)
	local text = Store.write(A, key, crc)
	B.frames[20] = nil; local ok, why = Store.read(B, text, key, crc); check.eq(ok, nil); check.eq(why, "cut")
	A.frames[20] = nil; ok, why = Store.write(A, key, crc); check.eq(ok, nil); check.eq(why, "cut")
	-- .. or go while it is at work
	A, B = element(4, 20), element(4, 20)
	local n = 0
	ok, why = Store.read(B, text, key, crc, function() n = n + 1 if n == 5 then B.frames[20] = nil B.flow = true end end)
	check.eq(ok, nil); check.eq(why, "cut"); check.eq(moving(B), 0)
end)

check.run("cl_fxstore: worked out once, written outside a fight, read from then on; the switch", function()
	local names = { "CLIENT", "include", "CreateClientConVar", "GetConVar", "hook", "file", "util", "RealTime", "SysTime", "KH2Sora" }
	local old = {}
	for i, n in ipairs(names) do old[i] = rawget(_G, n) or false end
	local cv, now, logs, think, files, fight, builds = { kh2sora_fx_store = 1 }, 10, {}, nil, {}, false, 0
	local function con(n) return { GetBool = function() return (cv[n] or 0) ~= 0 end } end
	_G.CLIENT, _G.GetConVar, _G.CreateClientConVar = true, con, con
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.hook = { Add = function(_, _, fn) think = fn end }
	local times, clock, deleted = {}, 0, 0
	_G.file = { Read = function(p, w) check.eq(w, "DATA") return files[p] end, Write = function(p, s) clock = clock + 1 files[p], times[p] = s, clock end, CreateDir = function() end,
		Exists = function(p, w) check.eq(w, "DATA") return files[p] ~= nil end, Delete = function(p) deleted = deleted + 1 files[p] = nil end, Time = function(p) return times[p] or 0 end,
		Find = function(p, w)
			check.eq(w, "DATA")
			local l, pre = {}, p:match("^(.-)%*") -- (as the engine: * is anything)
			for k in pairs(files) do if k:sub(1, #pre) == pre then l[#l + 1] = k:match("[^/]*$") end end
			table.sort(l)
			return l, {}
		end }
	local function at(e) return ("kh2sora/smooth/%s_%08x.dat"):format(e.store:gsub("[^%w_]", "-"), Store.key(e, crc)) end
	local function count(pre) local n = 0 for k in pairs(files) do if k:find(pre, 1, true) then n = n + 1 end end return n end
	_G.util = { CRC = crc }
	_G.RealTime, _G.SysTime = function() return now end, function() return 0 end
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end, FxReady = { fight = function() return fight end } }
	local build = Flow.build
	Flow.build = function(...) builds = builds + 1 return build(...) end
	local ok, err = pcall(function()
		dofile("addon/kh2sora/lua/kh2sora/cl_fxstore.lua")
		local St, nop = KH2Sora.FxStore, function() end
		local function wait(s) for _ = 1, s * 10 do now = now + 0.1 think() end end
		local function el(n) local e = element(n, 20) e.store = "bex390." .. n .. "~60" return e end
		local a = el(3)
		check.eq(type(St.job(a, nop)), "table"); check.eq(builds, 1); check.eq(a.flow, true)
		fight = true; wait(5); check.eq(next(files), nil, "not in a fight")
		St.job(el(4), nop); fight = false; think(); check.eq(files[at(el(3))] ~= nil, true); check.eq(files[at(el(4))], nil, "one at a time")
		wait(1); check.eq(files[at(el(4))] ~= nil, true)
		builds = 0
		local b = el(3); check.eq(type(St.job(b, nop)), "table"); check.eq(builds, 0, "read"); check.eq(Store.same(a, b), true)
		cv.kh2sora_test_fxstore = 1; St.job(el(3), nop); check.eq(builds, 1); check.eq(logs[#logs], "FX store same bex390.3~60"); local said, cut = #logs, el(3)
		St.job(cut, function() if cut.flow then cut.frames[#cut.frames] = nil end end); check.eq(#logs, said, "its late frames went while it was compared: no word"); cv.kh2sora_test_fxstore = 0
		-- a damaged file is worked out and written again
		local f3 = at(el(3))
		files[f3] = files[f3]:sub(1, 200)
		builds = 0; local c = el(3); St.job(c, nop); check.eq(builds, 1); check.eq(Store.same(a, c), true); wait(1); check.eq(#files[f3] > 200, true)
		-- a PC and a PS2-disc build by turns: the same name, two effects. Each keeps its own file; a third one (built again) takes the older one's place
		local function other(n) local e = element(n, 20) e.store = "bex390.3~60" return e end
		builds = 0; St.job(other(13), nop); wait(1); check.eq(builds, 1); check.eq(count("bex390-3-60_"), 2)
		St.job(el(3), nop); St.job(other(13), nop); check.eq(builds, 1, "by turns: both are read")
		check.eq(count("bex390-4-60_"), 1)
		local near = element(6, 20) near.store = "bex390.3"; St.job(near, nop); wait(1); check.eq(count("bex390-3_"), 1, "a name that begins the same is another effect"); check.eq(count("bex390-3-60_"), 2)
		files["kh2sora/smooth/bex390-3-60.dat"] = "from before"
		St.job(other(14), nop); wait(1); check.eq(count("bex390-3-60_"), 2); check.eq(files[f3], nil, "the oldest goes"); check.eq(files[at(other(13))] ~= nil and files[at(other(14))] ~= nil, true)
		check.eq(files["kh2sora/smooth/bex390-3-60.dat"], nil, "one of the first version, without a key: gone too"); check.eq(deleted, 2)
		file.Find = function() return nil end; St.job(other(15), nop); wait(1); check.eq(files[at(other(15))] ~= nil, true, "nothing found: no error")
		-- off: nothing read or written; without a name too
		cv.kh2sora_fx_store = 0; builds = 0; St.job(el(3), nop); check.eq(builds, 1); files = {}; St.job(el(5), nop); wait(1); check.eq(next(files), nil)
		cv.kh2sora_fx_store = 1; St.job(element(3, 20), nop); wait(1); check.eq(next(files), nil)
	end)
	Flow.build = build
	for i, n in ipairs(names) do _G[n] = old[i] or nil end
	if not ok then error(err, 0) end
end)

-- the code of core/fxflow.lua (without its comments: the public copy has other words there) and the number of its rules go together. It fails after a change: does FxFlow.build give anything else now? Then raise FxFlow.RULES. Put the new sum here
local SUM = { [1] = "39d23c33" }
check.run("a change of the smoothing's rules is not forgotten", function()
	local f = assert(io.open("addon/kh2sora/lua/kh2sora/core/fxflow.lua", "rb"))
	local s = f:read("*a"):gsub("\r\n", "\n"):gsub("%s*%-%-[^\n]*", "")
	f:close()
	check.eq(require("kh2sora.core.genload").hash(s), SUM[Flow.RULES])
end)

check.run("both files are sent and loaded", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"))
	local init = f:read("*a")
	f:close()
	for _, n in ipairs({ "core/fxstore", "cl_fxstore" }) do check.eq(init:find('AddCSLuaFile("kh2sora/' .. n .. '.lua")', 1, true) ~= nil, true, n) end
	check.eq(init:find('include("kh2sora/cl_fxstore.lua")', 1, true) ~= nil, true)
end)
