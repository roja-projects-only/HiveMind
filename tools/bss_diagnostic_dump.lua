-- tools/bss_diagnostic_dump.lua
-- Standalone 100% READ-ONLY diagnostic explorer for Bee Swarm Simulator (Delta / Roblox Lua 5.1).
-- NOT bundled into main.lua. Safe to execute directly in any Roblox executor.
--
-- Outputs two JSON files via writefile():
--   1. bss_diag_player_stats.json  — Complete raw ClientStatCache dump + CoreStats + LocalPlanters + BuffTile
--   2. bss_diag_game_catalogs.json — Full ReplicatedStorage ModuleScript index + catalog definitions
--      (beequip types/stat ranges/waxes, gear/masks/packs/collectors/sprinklers/planters crafting costs,
--       items/ingredients, bees/combos/buffs, etc.)
--
-- Zero FireServer / InvokeServer / hooks / gameplay mutations.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer

local getUpval = (debug and debug.getupvalue) or getupvalue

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

	local limit = maxDepth or 10
	if depth >= limit then
		return "[maxDepth:" .. tostring(limit) .. "]"
	end
	if seen[val] then
		return "[circular]"
	end
	seen[val] = true

	-- Determine whether table is a clean dense array (1..n) with no extra keys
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
			-- Skip pure methods inside catalog modules to keep JSON compact and readable
			if type(v) ~= "function" then
				out[tostring(k)] = sanitize(v, depth + 1, seen, limit)
			end
		end
	end

	seen[val] = nil
	return out
end

local function safeRequire(inst)
	if not inst or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, inst)
	if ok then
		return mod
	end
	return nil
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

local function encodeAndWrite(filename, tbl)
	if type(writefile) ~= "function" then
		warn("[BSS Diagnostic] Executor lacks writefile(); cannot write " .. filename)
		return 0
	end
	local okEnc, json = pcall(function()
		return HttpService:JSONEncode(tbl)
	end)
	if not okEnc or type(json) ~= "string" then
		warn("[BSS Diagnostic] JSONEncode failed for " .. filename .. ": " .. tostring(json))
		return 0
	end
	local okW, errW = pcall(writefile, filename, json)
	if not okW then
		warn("[BSS Diagnostic] writefile failed for " .. filename .. ": " .. tostring(errW))
		return 0
	end
	return #json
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

-- =========================================================================
-- PART 1: Complete Player Stats Dump (bss_diag_player_stats.json)
-- =========================================================================
print("[BSS Diagnostic] Reading ClientStatCache, CoreStats, LocalPlanters, BuffTile...")

local cscMod = safeRequire(getChildPath(RS, { "ClientStatCache" }))
local rawStats = nil
if cscMod and type(cscMod.Get) == "function" then
	if type(getUpval) == "function" then
		local okU, a, b = pcall(getUpval, cscMod.Get, 1)
		if okU then
			if type(a) == "table" then
				rawStats = a
			elseif type(b) == "table" then
				rawStats = b
			end
		end
	end
	if not rawStats then
		local okG, res = pcall(function()
			return cscMod:Get()
		end)
		if okG and type(res) == "table" then
			rawStats = res
		end
	end
end

local coreStatsOut = {}
local coreInst = LP:FindFirstChild("CoreStats")
if coreInst then
	local children = coreInst:GetChildren()
	for i = 1, #children do
		local c = children[i]
		if c:IsA("ValueBase") then
			coreStatsOut[c.Name] = sanitize(c.Value, 0, {}, 4)
		end
	end
end

local plantersOut = {}
local lpMod = safeRequire(getChildPath(RS, { "LocalPlanters" }))
if lpMod and type(lpMod.LoadPlanterData) == "function" and type(getUpval) == "function" then
	local okP, pd = pcall(getUpval, lpMod.LoadPlanterData, 1)
	if okP and type(pd) == "table" then
		plantersOut = sanitize(pd, 0, {}, 6)
	end
elseif lpMod then
	plantersOut = sanitize(lpMod, 0, {}, 6)
end

local buffTilesOut = {}
local btMod = safeRequire(getChildPath(RS, { "Gui", "TileDisplay", "BuffTile" }))
if btMod and type(btMod.GetBuffTile) == "function" and type(getUpval) == "function" then
	for idx = 1, 2 do
		local okB, grp = pcall(getUpval, btMod.GetBuffTile, idx)
		if okB and type(grp) == "table" and type(grp.TilesByTag) == "table" then
			local groupDump = {}
			for tag, tile in pairs(grp.TilesByTag) do
				groupDump[tostring(tag)] = sanitize(tile, 0, {}, 4)
			end
			buffTilesOut["group" .. tostring(idx)] = groupDump
		end
	end
end

local playerDump = {
	diagnosticVersion = "1.0",
	capturedAt = os.time(),
	capturedAtUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	user = {
		UserId = LP.UserId,
		Name = LP.Name,
		DisplayName = LP.DisplayName,
	},
	topLevelKeys = sortedKeys(rawStats),
	eggsKeys = (rawStats and type(rawStats.Eggs) == "table") and sortedKeys(rawStats.Eggs) or {},
	equippedAccessoryKeys = (rawStats and type(rawStats.EquippedAccessories) == "table") and sortedKeys(rawStats.EquippedAccessories) or {},
	ownedAccessoryKeys = (rawStats and type(rawStats.OwnedAccessories) == "table") and sortedKeys(rawStats.OwnedAccessories) or {},
	stats = sanitize(rawStats, 0, {}, 10),
	coreStats = coreStatsOut,
	localPlanters = plantersOut,
	activeBuffTiles = buffTilesOut,
}

local playerBytes = encodeAndWrite("bss_diag_player_stats.json", playerDump)
print(string.format("[BSS Diagnostic] Wrote bss_diag_player_stats.json (%d bytes, %d top-level keys)", playerBytes, #playerDump.topLevelKeys))

-- =========================================================================
-- PART 2: ReplicatedStorage Module Index & Game Catalogs
-- =========================================================================
print("[BSS Diagnostic] Scanning ReplicatedStorage catalog modules...")

local KEYWORDS = {
	"accessor",
	"beequip",
	"wax",
	"item",
	"egg",
	"collector",
	"sprinkler",
	"planter",
	"shop",
	"recipe",
	"craft",
	"gear",
	"tool",
	"mask",
	"boot",
	"belt",
	"guard",
	"pack",
	"bag",
	"hive",
	"bee",
	"combo",
	"buff",
	"nectar",
	"badge",
	"quest",
	"amulet",
	"sticker",
	"drive",
	"cost",
	"price",
	"stat",
	"modif",
}

local GETTER_NAMES = { "GetTypes", "GetAll", "GetInfo", "GetData", "GetItems", "GetRecipes", "GetDefs", "Get" }

local function matchesKeyword(nameLower)
	for i = 1, #KEYWORDS do
		if string.find(nameLower, KEYWORDS[i], 1, true) then
			return true
		end
	end
	return false
end

local function isHeavyTemplate(pathLower)
	if string.find(pathLower, "model", 1, true) then
		return true
	end
	if string.find(pathLower, "particle", 1, true) then
		return true
	end
	if string.find(pathLower, "sound", 1, true) then
		return true
	end
	return false
end

local moduleIndex = {}
local catalogs = {}
local catalogErrors = {}
local catalogCount = 0

local descendants = RS:GetDescendants()
for i = 1, #descendants do
	local inst = descendants[i]
	if inst:IsA("ModuleScript") then
		local okF, full = pcall(function()
			return inst:GetFullName()
		end)
		if okF and type(full) == "string" then
			moduleIndex[#moduleIndex + 1] = full
			local lower = string.lower(full)
			if matchesKeyword(lower) and not isHeavyTemplate(lower) then
				local okReq, mod = pcall(require, inst)
				if not okReq then
					catalogErrors[full] = tostring(mod)
				elseif type(mod) == "table" then
					local dataCount = 0
					for _, v in pairs(mod) do
						if type(v) ~= "function" then
							dataCount = dataCount + 1
						end
					end

					local entry = {
						dataFieldCount = dataCount,
						keys = sortedKeys(mod),
						data = sanitize(mod, 0, {}, 8),
					}

					-- Also probe zero-arg getter methods when a module exposes functions instead of raw tables
					if dataCount <= 3 then
						local probes = {}
						for g = 1, #GETTER_NAMES do
							local gn = GETTER_NAMES[g]
							if type(mod[gn]) == "function" then
								local okCall, res = pcall(mod[gn])
								if okCall and type(res) == "table" then
									probes[gn] = sanitize(res, 0, {}, 8)
								else
									local okCall2, res2 = pcall(mod[gn], mod)
									if okCall2 and type(res2) == "table" then
										probes[gn] = sanitize(res2, 0, {}, 8)
									end
								end
							end
						end
						local hasProbe = false
						for _ in pairs(probes) do
							hasProbe = true
							break
						end
						if hasProbe then
							entry.getterResults = probes
						end
					end

					catalogs[full] = entry
					catalogCount = catalogCount + 1
				end
			end
		end
	end
end

table.sort(moduleIndex)

local catalogDump = {
	diagnosticVersion = "1.0",
	capturedAt = os.time(),
	capturedAtUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	totalModules = #moduleIndex,
	catalogModulesDumped = catalogCount,
	moduleIndex = moduleIndex,
	catalogs = catalogs,
	catalogErrors = catalogErrors,
}

local catalogBytes = encodeAndWrite("bss_diag_game_catalogs.json", catalogDump)
print(string.format("[BSS Diagnostic] Wrote bss_diag_game_catalogs.json (%d bytes, %d/%d modules dumped)", catalogBytes, catalogCount, #moduleIndex))
print("[BSS Diagnostic] Done! Upload both JSON files for full snapshot mapping.")
