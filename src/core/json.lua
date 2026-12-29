-- core/json.lua — Formatting helpers & Roblox-safe JSON encoder/decoder on _G.BlueHiveSync.Util.
local G = _G.BlueHiveSync
local Http = G.Services.Http

local U = {}

function U.num(v)
	if type(v) ~= "number" then
		return tostring(v)
	end
	if v ~= v then
		return "NaN"
	end
	if v == math.huge then
		return "inf"
	end
	if v == -math.huge then
		return "-inf"
	end
	if v == math.floor(v) and math.abs(v) < 1e16 then
		return string.format("%d", v)
	end
	return string.format("%.10g", v)
end

function U.short(n)
	n = tonumber(n) or 0
	local a = math.abs(n)
	if a >= 1e15 then
		return string.format("%.2fQa", n / 1e15)
	end
	if a >= 1e12 then
		return string.format("%.2fT", n / 1e12)
	end
	if a >= 1e9 then
		return string.format("%.2fB", n / 1e9)
	end
	if a >= 1e6 then
		return string.format("%.2fM", n / 1e6)
	end
	if a >= 1e3 then
		return string.format("%.1fK", n / 1e3)
	end
	return string.format("%d", math.floor(n + 0.5))
end

function U.cd(sec)
	sec = math.max(0, math.floor(sec or 0))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	return string.format("%02d:%02d:%02d", h, m, s)
end

function U.trim(s)
	return tostring(s or ""):match("^%s*(.-)%s*$") or ""
end

function U.r2(v)
	return math.floor((tonumber(v) or 0) * 100 + 0.5) / 100
end

function U.mask(s)
	s = U.trim(s)
	if s == "" then
		return ""
	end
	if #s <= 8 then
		return string.rep("*", #s)
	end
	return "..." .. string.sub(s, -8)
end

function U.exec()
	if type(identifyexecutor) == "function" then
		local ok, n = pcall(identifyexecutor)
		if ok and n then
			return tostring(n)
		end
	end
	return "Roblox"
end

function U.srvNow()
	local ok, n = pcall(function()
		return workspace:GetServerTimeNow()
	end)
	if ok and type(n) == "number" then
		return n
	end
	return os.time()
end

function U.esc(s)
	return (s:gsub('[%z\1-\31\\"]', function(c)
		if c == '"' then
			return '\\"'
		elseif c == "\\" then
			return "\\\\"
		elseif c == "\n" then
			return "\\n"
		elseif c == "\r" then
			return "\\r"
		elseif c == "\t" then
			return "\\t"
		end
		return string.format("\\u%04x", string.byte(c))
	end))
end

local ARR_MT = {}

function U.arr(t)
	local out = {}
	if type(t) == "table" then
		for i = 1, #t do
			out[i] = t[i]
		end
	end
	return setmetatable(out, ARR_MT)
end

function U.isArr(t)
	if getmetatable(t) == ARR_MT then
		return true
	end
	local n = 0
	local m = 0
	for k in pairs(t) do
		if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
			return false
		end
		if k > m then
			m = k
		end
		n = n + 1
	end
	if n == 0 or n ~= m then
		return false
	end
	for i = 1, m do
		if t[i] == nil then
			return false
		end
	end
	return true
end

function U.enc(v, dp, seen)
	dp = dp or 0
	seen = seen or {}
	if v == nil then
		return "null"
	end
	local t = typeof(v)
	if t == "boolean" then
		return tostring(v)
	end
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			return '"' .. tostring(v) .. '"'
		end
		return U.num(v)
	end
	if t == "string" then
		return '"' .. U.esc(v) .. '"'
	end
	if t == "Instance" then
		return '"' .. U.esc(v:GetFullName()) .. '"'
	end
	if t ~= "table" then
		return '"' .. U.esc(tostring(v)) .. '"'
	end
	if seen[v] then
		return '"<cycle>"'
	end
	if dp > 14 then
		return '"<max depth>"'
	end
	seen[v] = true
	local out
	if U.isArr(v) then
		local p = {}
		for i = 1, #v do
			p[i] = U.enc(v[i], dp + 1, seen)
		end
		out = "[" .. table.concat(p, ",") .. "]"
	else
		local ks = {}
		local p = {}
		for k in pairs(v) do
			ks[#ks + 1] = k
		end
		table.sort(ks, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for i = 1, #ks do
			local k = ks[i]
			p[i] = '"' .. U.esc(tostring(k)) .. '":' .. U.enc(v[k], dp + 1, seen)
		end
		out = "{" .. table.concat(p, ",") .. "}"
	end
	seen[v] = nil
	return out
end

function U.dec(b)
	if type(b) ~= "string" or b == "" then
		return nil
	end
	local ok, d = pcall(function()
		return Http:JSONDecode(b)
	end)
	if ok and type(d) == "table" then
		return d
	end
	return nil
end

function U.readJson(p)
	if type(readfile) ~= "function" or type(isfile) ~= "function" then
		return nil
	end
	local okE, ex = pcall(isfile, p)
	if not (okE and ex) then
		return nil
	end
	local okR, raw = pcall(readfile, p)
	if okR and type(raw) == "string" then
		return U.dec(raw)
	end
	return nil
end

function U.writeJson(p, data)
	if type(writefile) ~= "function" then
		return false
	end
	local ok = pcall(writefile, p, U.enc(data))
	return ok
end

G.Util = U
return U
