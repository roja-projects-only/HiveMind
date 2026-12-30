-- tools/bss_diagnostic_v2_catalogs.lua
-- Standalone 100% READ-ONLY Diagnostic v2 probe for Bee Swarm Simulator (Delta / Roblox Lua 5.1).
-- NOT bundled into main.lua. Safe to execute directly in any Roblox executor.
--
-- Targets the getter/upvalue-only ReplicatedStorage catalog modules that v1 couldn't dump:
--   Collectors, Sprinklers, BlenderRecipes, Backpacks, Parachutes,
--   Beequips.BeequipCaseTypes, BeeStats.BeeMutations, HiveCombos, BeeTypes,
--   Activatables.Shops, ShopTools
--
-- Output: bss_diag_v2_catalogs.json (via writefile)
-- Zero FireServer / InvokeServer / hooks / gameplay mutations.

local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local getUpval = (debug and debug.getupvalue) or getupvalue
local getUpvals = (debug and debug.getupvalues) or getupvalues

local function sanitize(val, depth, seen, maxDepth)
	local t = typeof and typeof(val) or type(val)
	if t == "nil" or t == "boolean" or t == "string" then
		return val
	end
	if t == "number" then
		if val ~= val or val == math.huge or val == -math.huge then
			return tostring(val)
		end
		return val
	end
	if t == "function" then
		return "[function]"
	end
	if t == "Instance" then
		local ok, full = pcall(function()
			return val:GetFullName()
		end)
		return "[Instance:" .. tostring(val.ClassName) .. "] " .. (ok and tostring(full) or tostring(val.Name))
	end
	if t == "Vector3" then
		return { _type = "Vector3", x = val.X, y = val.Y, z = val.Z }
	end
	if t == "Vector2" then
		return { _type = "Vector2", x = val.X, y = val.Y }
	end
	if t == "Color3" then
		return { _type = "Color3", r = val.R, g = val.G, b = val.B }
	end
	if t == "EnumItem" then
		return "[Enum] " .. tostring(val)
	end
	if t ~= "table" then
		return "[" .. tostring(t) .. "] " .. tostring(val)
	end

	local limit = maxDepth or 9
	if depth >= limit then
		return "[maxDepth:" .. tostring(limit) .. "]"
	end
	if seen[val] then
		return "[circular]"
	end
	seen[val] = true

	local isArr = true
	local count = 0
	local maxIdx = 0
	for k in pairs(val) do
		count = count + 1
		if type(k) == "number" and k >= 1 and math.floor(k) == k then
			if k > maxIdx then
				maxIdx = k
			end
		else
			isArr = false
		end
	end

	local out = {}
	if isArr and count > 0 and maxIdx == count then
		for i = 1, count do
			out[i] = sanitize(val[i], depth + 1, seen, limit)
		end
	else
		local keys = {}
		for k in pairs(val) do
			keys[#keys + 1] = k
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		for i = 1, #keys do
			local k = keys[i]
			local v = val[k]
			if type(v) ~= "function" then
				out[tostring(k)] = sanitize(v, depth + 1, seen, limit)
			end
		end
	end

	seen[val] = nil
	return out
end

local function sortedKeys(tbl)
	local keys = {}
	if type(tbl) == "table" then
		for k in pairs(tbl) do
			keys[#keys + 1] = tostring(k)
		end
		table.sort(keys)
	end
	return keys
end

local function getChildPath(root, names)
	local node = root
	for i = 1, #names do
		if not node then
			return nil
		end
		node = node:FindFirstChild(names[i])
	end
	return node
end

local function safeRequire(names)
	local inst = getChildPath(RS, names)
	if not inst or not inst:IsA("ModuleScript") then
		return nil, "ModuleScript not found"
	end
	local ok, mod = pcall(require, inst)
	if not ok then
		return nil, tostring(mod)
	end
	return mod, nil
end

local function extractUpvalues(fn, maxIdx)
	local out = {}
	if type(fn) ~= "function" then
		return out
	end
	if type(getUpvals) == "function" then
		local ok, ups = pcall(getUpvals, fn)
		if ok and type(ups) == "table" then
			for k, v in pairs(ups) do
				if type(v) == "table" then
					out["u" .. tostring(k)] = sanitize(v, 0, {}, 9)
				elseif type(v) ~= "function" and type(v) ~= "nil" then
					out["u" .. tostring(k)] = sanitize(v, 0, {}, 3)
				end
			end
			return out
		end
	end
	if type(getUpval) == "function" then
		local limit = maxIdx or 12
		for i = 1, limit do
			local ok, a, b = pcall(getUpval, fn, i)
			if not ok then
				break
			end
			local val = nil
			local key = "u" .. tostring(i)
			if b ~= nil then
				key = tostring(a)
				val = b
			elseif a ~= nil then
				val = a
			end
			if type(val) == "table" then
				out[key] = sanitize(val, 0, {}, 9)
			elseif val ~= nil and type(val) ~= "function" then
				out[key] = sanitize(val, 0, {}, 3)
			end
		end
	end
	return out
end

local function probeGetter(mod, fnName, arg)
	local fn = mod[fnName]
	if type(fn) ~= "function" then
		return nil
	end
	if arg ~= nil then
		local ok1, r1 = pcall(fn, arg)
		if ok1 and r1 ~= nil then
			return sanitize(r1, 0, {}, 9)
		end
		local ok2, r2 = pcall(fn, mod, arg)
		if ok2 and r2 ~= nil then
			return sanitize(r2, 0, {}, 9)
		end
		return nil
	end
	local ok1, r1 = pcall(fn)
	if ok1 and r1 ~= nil then
		return sanitize(r1, 0, {}, 9)
	end
	local ok2, r2 = pcall(fn, mod)
	if ok2 and r2 ~= nil then
		return sanitize(r2, 0, {}, 9)
	end
	return nil
end

local function probeModule(label, pathParts, options)
	local opts = options or {}
	local mod, err = safeRequire(pathParts)
	if not mod then
		return { ok = false, error = err }
	end
	if type(mod) ~= "table" then
		return { ok = true, valueType = type(mod), data = sanitize(mod, 0, {}, 6) }
	end

	local res = {
		ok = true,
		keys = sortedKeys(mod),
		data = sanitize(mod, 0, {}, 9),
		upvalues = {},
		zeroArgResults = {},
		keyedResults = {},
	}

	local upFns = opts.upvalFns or {}
	for i = 1, #upFns do
		local fnName = upFns[i]
		if type(mod[fnName]) == "function" then
			local ups = extractUpvalues(mod[fnName], 12)
			local hasAny = false
			for _ in pairs(ups) do
				hasAny = true
				break
			end
			if hasAny then
				res.upvalues[fnName] = ups
			end
		end
	end

	local zeroFns = opts.zeroArgFns or {}
	for i = 1, #zeroFns do
		local fnName = zeroFns[i]
		local r = probeGetter(mod, fnName, nil)
		if r ~= nil then
			res.zeroArgResults[fnName] = r
		end
	end

	if opts.keyedFn and type(opts.keysToProbe) == "table" then
		local kr = {}
		for i = 1, #opts.keysToProbe do
			local k = opts.keysToProbe[i]
			local r = probeGetter(mod, opts.keyedFn, k)
			if r ~= nil then
				kr[tostring(k)] = r
			end
		end
		res.keyedResults[opts.keyedFn] = kr
	end

	print(string.format("[BSS Diag v2] Probed %s (%d keys)", label, #res.keys))
	return res
end

print("[BSS Diag v2] Starting targeted upvalue & getter probe...")

local COLLECTOR_NAMES = {
	"Scooper", "Clippers", "Magnet", "Vacuum", "Super-Scooper",
	"Pulsar", "Electro-Magnet", "Scissors", "Honey Dipper",
	"Bubble Wand", "Scythe", "Golden Rake", "Spark Staff",
	"Porcelain Dipper", "Petal Wand", "Tide Popper", "Dark Scythe", "Gummyballer",
}

local SPRINKLER_NAMES = {
	"Basic Sprinkler", "Silver Soakers", "Golden Gushers",
	"Diamond Drenchers", "The Supreme Saturator",
}

local BLENDER_KEYS = {
	"RedExtract", "BlueExtract", "Enzymes", "Oil", "Glue",
	"TropicalDrink", "Glitter", "StarJelly", "PurplePotion", "SuperSmoothie",
	"SoftWax", "HardWax", "CausticWax", "SwirledWax", "Turpentine",
}

local modules = {
	Collectors = probeModule("Collectors", { "Collectors" }, {
		upvalFns = { "Get", "Exists", "GetStat" },
		keyedFn = "Get",
		keysToProbe = COLLECTOR_NAMES,
	}),
	Sprinklers = probeModule("Sprinklers", { "Sprinklers" }, {
		upvalFns = { "Get", "Exists", "GetStat" },
		keyedFn = "Get",
		keysToProbe = SPRINKLER_NAMES,
	}),
	BlenderRecipes = probeModule("BlenderRecipes", { "BlenderRecipes" }, {
		upvalFns = { "Get" },
		zeroArgFns = { "Get" },
		keyedFn = "Get",
		keysToProbe = BLENDER_KEYS,
	}),
	Backpacks = probeModule("Backpacks", { "Backpacks" }, {
		upvalFns = { "Get", "Exists", "GetStat", "GetTypes" },
		zeroArgFns = { "GetTypes", "GetAll", "Get" },
	}),
	Parachutes = probeModule("Parachutes", { "Parachutes" }, {
		upvalFns = { "Get", "Exists", "GetStat", "GetTypes" },
		zeroArgFns = { "GetTypes", "GetAll", "Get" },
	}),
	BeequipCaseTypes = probeModule("BeequipCaseTypes", { "Beequips", "BeequipCaseTypes" }, {
		upvalFns = { "Get", "GetSize" },
		zeroArgFns = { "Get", "GetTypes", "GetAll" },
	}),
	BeeMutations = probeModule("BeeMutations", { "BeeStats", "BeeMutations" }, {
		upvalFns = { "Get", "GetMutationDef", "GetMutationTypes", "GetMutations" },
		zeroArgFns = { "GetMutationTypes", "GetMutations", "Get" },
	}),
	HiveCombos = probeModule("HiveCombos", { "HiveCombos" }, {
		upvalFns = { "Get", "GetAll", "GetShapes", "Resolve" },
		zeroArgFns = { "GetAll", "GetShapes", "Get" },
	}),
	BeeTypes = probeModule("BeeTypes", { "BeeTypes" }, {
		upvalFns = { "Get", "GetTypes", "GetAll" },
		zeroArgFns = { "GetTypes", "GetAll", "Get" },
	}),
	Shops = probeModule("Activatables.Shops", { "Activatables", "Shops" }, {
		upvalFns = { "Search", "ButtonEffect" },
	}),
	ShopTools = probeModule("ShopTools", { "ShopTools" }, {
		upvalFns = { "Get", "GetShop", "GetItems", "Open", "Init" },
		zeroArgFns = { "GetAll", "GetShops", "GetItems" },
	}),
}

-- Also check if Workspace shops hold any extra item cost metadata (read-only)
local dump = {
	diagnosticVersion = "2.0",
	capturedAt = os.time(),
	capturedAtUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	hasGetUpvalues = type(getUpvals) == "function",
	hasGetUpvalue = type(getUpval) == "function",
	modules = modules,
}

if type(writefile) ~= "function" then
	warn("[BSS Diag v2] Executor lacks writefile(); cannot save bss_diag_v2_catalogs.json")
	return
end

local okEnc, json = pcall(function()
	return HttpService:JSONEncode(dump)
end)
if not okEnc or type(json) ~= "string" then
	warn("[BSS Diag v2] JSONEncode failed: " .. tostring(json))
	return
end

local okW, errW = pcall(writefile, "bss_diag_v2_catalogs.json", json)
if not okW then
	warn("[BSS Diag v2] writefile failed: " .. tostring(errW))
	return
end

print(string.format("[BSS Diag v2] Wrote bss_diag_v2_catalogs.json (%d bytes). Share this file to replace wiki recipes with exact live client catalogs!", #json))
