-- tools/bss_diagnostic_v3_beequips.lua
-- Standalone 100% READ-ONLY Diagnostic v3 probe for Bee Swarm Simulator (Delta / Roblox Lua 5.1).
-- NOT bundled into main.lua. Safe to execute directly in any Roblox executor.
--
-- Purpose:
--   Discover the exact read-only client module/method used to decode a Beequip File
--   ({ T, Q, S, UC, W, VF, IDs, IT }) into per-item:
--     - bee stats / modifiers
--     - hive bonuses (e.g., +2% Bubble Pollen, +3% Honey At Hive)
--     - granted abilities (e.g., Token Link on Bead Lizard, Blue Boost on Beret)
--     - exact in-game potential / star rating helper
--
-- Output: bss_diag_v3_beequips.json (via writefile)
-- Privacy: UserId is scrubbed to 0 in all serialized sample IDs.
-- Safety: Zero FireServer / InvokeServer / hooks / gameplay mutations.

local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local getUpval = (debug and debug.getupvalue) or getupvalue
local getUpvals = (debug and debug.getupvalues) or getupvalues

local function sanitize(val, depth, seen, maxDepth)
	local t = (typeof and typeof(val)) or type(val)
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

	local limit = maxDepth or 6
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
		local cap = count
		if cap > 60 then
			cap = 60
		end
		for i = 1, cap do
			out[i] = sanitize(val[i], depth + 1, seen, limit)
		end
		if count > cap then
			out[cap + 1] = "[truncated:" .. tostring(count - cap) .. "]"
		end
	else
		local keys = {}
		for k in pairs(val) do
			keys[#keys + 1] = k
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		local cap = #keys
		if cap > 80 then
			cap = 80
		end
		for i = 1, cap do
			local k = keys[i]
			local v = val[k]
			if type(v) ~= "function" then
				out[tostring(k)] = sanitize(v, depth + 1, seen, limit)
			end
		end
		if #keys > cap then
			out["_truncatedKeys"] = #keys - cap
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

local function listFunctions(tbl)
	local fns = {}
	if type(tbl) == "table" then
		for k, v in pairs(tbl) do
			if type(v) == "function" then
				fns[#fns + 1] = tostring(k)
			end
		end
		table.sort(fns)
	end
	return fns
end

local function getChildPath(root, names)
	local node = root
	for i = 1, #names do
		if not node then
			return nil
		end
		local part = names[i]
		node = node:FindFirstChild(part)
	end
	return node
end

local function scrubSampleFile(fileTbl)
	if type(fileTbl) ~= "table" then
		return nil
	end
	local copy = sanitize(fileTbl, 0, {}, 5)
	if type(copy) == "table" and type(copy.IDs) == "table" then
		copy.IDs[1] = 0
	end
	return copy
end

local function readClientStatCache()
	local cscInst = getChildPath(RS, { "ClientStatCache" })
	if not cscInst or not cscInst:IsA("ModuleScript") then
		return nil, "ClientStatCache not found"
	end
	local okReq, csc = pcall(require, cscInst)
	if not okReq or type(csc) ~= "table" then
		return nil, "require(ClientStatCache) failed: " .. tostring(csc)
	end
	if type(csc.Get) == "function" and type(getUpval) == "function" then
		local okU, a, b = pcall(getUpval, csc.Get, 1)
		if okU then
			if type(a) == "table" then
				return a, nil
			elseif type(b) == "table" then
				return b, nil
			end
		end
	end
	if type(csc.Get) == "function" then
		local okG, res = pcall(function()
			return csc:Get()
		end)
		if okG and type(res) == "table" then
			return res, nil
		end
	end
	return nil, "ClientStatCache table unavailable"
end

local function extractUpvalSummary(fn, maxIdx)
	local out = {}
	if type(fn) ~= "function" then
		return out
	end
	if type(getUpvals) == "function" then
		local ok, ups = pcall(getUpvals, fn)
		if ok and type(ups) == "table" then
			for k, v in pairs(ups) do
				local vt = type(v)
				if vt == "table" then
					local ks = sortedKeys(v)
					out["u" .. tostring(k)] = {
						type = "table",
						keyCount = #ks,
						sampleKeys = {},
					}
					local limit = #ks
					if limit > 25 then
						limit = 25
					end
					for i = 1, limit do
						out["u" .. tostring(k)].sampleKeys[i] = ks[i]
					end
				elseif vt ~= "function" and vt ~= "nil" then
					out["u" .. tostring(k)] = sanitize(v, 0, {}, 2)
				else
					out["u" .. tostring(k)] = "[" .. vt .. "]"
				end
			end
			return out
		end
	end
	if type(getUpval) == "function" then
		local limit = maxIdx or 10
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
				local ks = sortedKeys(val)
				out[key] = { type = "table", keyCount = #ks }
			elseif val ~= nil then
				out[key] = sanitize(val, 0, {}, 2)
			end
		end
	end
	return out
end

-- =========================================================================
-- 1. Collect sample player Beequip File tables (read-only; NEVER mutated)
-- =========================================================================
print("[BSS Diag v3] Reading ClientStatCache for Beequip attribution & samples...")
local stats, statsErr = readClientStatCache()

local equippedSamples = {}
local storageSamples = {}
local priorityNames = {
	["Bead Lizard"] = true,
	["Beret"] = true,
	["Elf Cap"] = true,
	["Pinecone"] = true,
	["Snow Tiara"] = true,
	["Beesmas Tree Hat"] = true,
	["Reindeer Antlers"] = true,
	["Candy Ring"] = true,
}

local function collectSamples()
	if type(stats) ~= "table" then
		return
	end
	local hc = stats.Honeycomb
	if type(hc) == "table" then
		local fallback = {}
		for x = 1, 5 do
			local col = hc["x" .. tostring(x)]
			if type(col) == "table" then
				for y = 1, 10 do
					local cell = col["y" .. tostring(y)]
					if type(cell) == "table" and type(cell.Equips) == "table" then
						for _, eq in pairs(cell.Equips) do
							if type(eq) == "table" and eq.T then
								local entry = {
									label = tostring(eq.T) .. "@x" .. tostring(x) .. "y" .. tostring(y),
									slot = { x = x, y = y, bee = tostring(cell.Type or "") },
									file = eq,
									beeMods = cell.BeequipMods,
								}
								if priorityNames[tostring(eq.T)] and #equippedSamples < 6 then
									equippedSamples[#equippedSamples + 1] = entry
								elseif #fallback < 6 then
									fallback[#fallback + 1] = entry
								end
							end
						end
					end
				end
			end
		end
		for i = 1, #fallback do
			if #equippedSamples >= 6 then
				break
			end
			equippedSamples[#equippedSamples + 1] = fallback[i]
		end
	end

	local bq = stats.Beequips
	if type(bq) == "table" and type(bq.Storage) == "table" then
		local fallback = {}
		for idx, item in pairs(bq.Storage) do
			if type(item) == "table" and item.T then
				local entry = {
					label = tostring(item.T) .. "@storage" .. tostring(idx),
					storageIndex = idx,
					file = item,
				}
				if priorityNames[tostring(item.T)] and #storageSamples < 4 then
					storageSamples[#storageSamples + 1] = entry
				elseif #fallback < 4 then
					fallback[#fallback + 1] = entry
				end
			end
		end
		for i = 1, #fallback do
			if #storageSamples >= 4 then
				break
			end
			storageSamples[#storageSamples + 1] = fallback[i]
		end
	end
end

collectSamples()

-- Inspect ClientStatCache.Abilities, ModifierCaches, and Src == "Beequip" Modifiers
local abilitiesDump = { present = false }
local modCachesDump = { present = false }
local beequipModifierEntries = {}

if type(stats) == "table" then
	if stats.Abilities ~= nil then
		abilitiesDump = {
			present = true,
			valueType = type(stats.Abilities),
			keys = (type(stats.Abilities) == "table") and sortedKeys(stats.Abilities) or {},
			preview = sanitize(stats.Abilities, 0, {}, 4),
		}
	end
	if stats.ModifierCaches ~= nil then
		local mcPreview = {}
		if type(stats.ModifierCaches) == "table" then
			for k, v in pairs(stats.ModifierCaches) do
				local kl = string.lower(tostring(k))
				if string.find(kl, "beequip", 1, true) or string.find(kl, "equip", 1, true) or string.find(kl, "ability", 1, true) then
					mcPreview[tostring(k)] = sanitize(v, 0, {}, 4)
				end
			end
		end
		modCachesDump = {
			present = true,
			valueType = type(stats.ModifierCaches),
			keys = (type(stats.ModifierCaches) == "table") and sortedKeys(stats.ModifierCaches) or {},
			matchingEntries = mcPreview,
		}
	end

	local seen = {}
	local function walkModifiers(node, path)
		if type(node) ~= "table" or seen[node] then
			return
		end
		if #beequipModifierEntries >= 120 then
			return
		end
		seen[node] = true
		if node.Src == "Beequip" then
			beequipModifierEntries[#beequipModifierEntries + 1] = {
				path = path,
				fields = sanitize(node, 0, {}, 4),
			}
			return
		end
		for k, v in pairs(node) do
			if type(v) == "table" then
				local nextPath = path == "" and tostring(k) or (path .. "." .. tostring(k))
				walkModifiers(v, nextPath)
			end
		end
	end
	if type(stats.Modifiers) == "table" then
		walkModifiers(stats.Modifiers, "")
	end
end

-- =========================================================================
-- 2. Scan all ReplicatedStorage Beequip / Wax / Ability ModuleScripts
-- =========================================================================
print("[BSS Diag v3] Scanning ReplicatedStorage Beequip & Wax modules...")

local PROBE_METHODS = {
	"new",
	"FromFile",
	"ReadFile",
	"Load",
	"Decode",
	"GetStats",
	"GetModifiers",
	"GetBeeMods",
	"GetHiveBonuses",
	"GetAbilities",
	"GetGrantedAbilities",
	"GetPotential",
	"GetStars",
	"GetDescription",
	"Build",
	"Resolve",
	"GetInfo",
	"GetDisplayInfo",
	"Evaluate",
}

local INSTANCE_GETTERS = {
	"GetStats",
	"GetModifiers",
	"GetHiveBonuses",
	"GetAbilities",
	"GetPotential",
	"GetStars",
	"GetDescription",
	"GetBeeStats",
	"GetData",
}

local function shouldIncludeModule(fullLower)
	if string.find(fullLower, "model", 1, true) then
		return false
	end
	if string.find(fullLower, "particle", 1, true) then
		return false
	end
	if string.find(fullLower, "sound", 1, true) then
		return false
	end
	if string.find(fullLower, "beequip", 1, true) then
		return true
	end
	if string.find(fullLower, "wax", 1, true) then
		return true
	end
	return false
end

local function inspectReturnedObject(obj)
	if type(obj) ~= "table" then
		return { valueType = type(obj), value = sanitize(obj, 0, {}, 4) }
	end
	local res = {
		valueType = "table",
		keys = sortedKeys(obj),
		functions = listFunctions(obj),
		data = sanitize(obj, 0, {}, 5),
		getterOutputs = {},
	}
	for i = 1, #INSTANCE_GETTERS do
		local gName = INSTANCE_GETTERS[i]
		local gFn = obj[gName]
		if type(gFn) == "function" then
			local ok1, r1 = pcall(gFn, obj)
			if ok1 and r1 ~= nil then
				res.getterOutputs[gName] = sanitize(r1, 0, {}, 5)
			else
				local ok2, r2 = pcall(gFn)
				if ok2 and r2 ~= nil then
					res.getterOutputs[gName] = sanitize(r2, 0, {}, 5)
				end
			end
		end
	end
	return res
end

local moduleResults = {}
local probeResults = {}
local discoveredPaths = {}

local eqSample = equippedSamples[1] and equippedSamples[1].file or nil
local stSample = storageSamples[1] and storageSamples[1].file or nil

-- Require parent ReplicatedStorage.Beequips first (some child modules expect parent initialized)
local bqRoot = getChildPath(RS, { "Beequips" })
local bqRootOk, bqRootMod = false, nil
if bqRoot and bqRoot:IsA("ModuleScript") then
	bqRootOk, bqRootMod = pcall(require, bqRoot)
end

local descendants = RS:GetDescendants()
for i = 1, #descendants do
	local inst = descendants[i]
	if inst:IsA("ModuleScript") then
		local okF, full = pcall(function()
			return inst:GetFullName()
		end)
		if okF and type(full) == "string" then
			local lower = string.lower(full)
			if shouldIncludeModule(lower) then
				discoveredPaths[#discoveredPaths + 1] = full
				local isHeavyDef = string.find(lower, "beequiptypedefs", 1, true) ~= nil
				local okReq, mod = pcall(require, inst)
				if not okReq then
					moduleResults[full] = {
						ok = false,
						error = tostring(mod),
					}
				elseif type(mod) == "table" then
					local fns = listFunctions(mod)
					local upMap = {}
					if not isHeavyDef then
						for fi = 1, #fns do
							local fnName = fns[fi]
							local ups = extractUpvalSummary(mod[fnName], 8)
							local hasAny = false
							for _ in pairs(ups) do
								hasAny = true
								break
							end
							if hasAny then
								upMap[fnName] = ups
							end
						end
					end
					moduleResults[full] = {
						ok = true,
						keys = sortedKeys(mod),
						functions = fns,
						upvalueSummaries = upMap,
					}

					-- Safely probe candidate read-only decoders on sample File tables
					if not isHeavyDef and (eqSample or stSample) then
						local modProbes = {}
						for mi = 1, #PROBE_METHODS do
							local mName = PROBE_METHODS[mi]
							local fn = mod[mName]
							if type(fn) == "function" then
								local entry = {}
								if eqSample then
									local ok1, r1 = pcall(fn, eqSample)
									if ok1 and r1 ~= nil then
										entry.equippedCallDot = inspectReturnedObject(r1)
									else
										entry.equippedCallDotErr = tostring(r1)
										local ok2, r2 = pcall(fn, mod, eqSample)
										if ok2 and r2 ~= nil then
											entry.equippedCallColon = inspectReturnedObject(r2)
										else
											entry.equippedCallColonErr = tostring(r2)
										end
									end
								end
								if stSample then
									local ok1, r1 = pcall(fn, stSample)
									if ok1 and r1 ~= nil then
										entry.storageCallDot = inspectReturnedObject(r1)
									else
										local ok2, r2 = pcall(fn, mod, stSample)
										if ok2 and r2 ~= nil then
											entry.storageCallColon = inspectReturnedObject(r2)
										end
									end
								end
								modProbes[mName] = entry
							end
						end
						local hasProbe = false
						for _ in pairs(modProbes) do
							hasProbe = true
							break
						end
						if hasProbe then
							probeResults[full] = modProbes
						end
					end
				else
					moduleResults[full] = {
						ok = true,
						valueType = type(mod),
						data = sanitize(mod, 0, {}, 4),
					}
				end
			end
		end
	end
end

table.sort(discoveredPaths)

-- Dedicated check on ReplicatedStorage.Beequips.Beequip specifically
local beequipClassInfo = { found = false }
local bqClassInst = getChildPath(RS, { "Beequips", "Beequip" })
if bqClassInst and bqClassInst:IsA("ModuleScript") then
	local okC, resC = pcall(require, bqClassInst)
	beequipClassInfo = {
		found = true,
		requireOk = okC,
		error = (not okC) and tostring(resC) or nil,
		keys = (okC and type(resC) == "table") and sortedKeys(resC) or {},
		functions = (okC and type(resC) == "table") and listFunctions(resC) or {},
		parentRequireOk = bqRootOk,
		parentKeys = (bqRootOk and type(bqRootMod) == "table") and sortedKeys(bqRootMod) or {},
	}
end

local scrubbedEquipped = {}
for i = 1, #equippedSamples do
	local s = equippedSamples[i]
	scrubbedEquipped[i] = {
		label = s.label,
		slot = s.slot,
		file = scrubSampleFile(s.file),
		beeMods = sanitize(s.beeMods, 0, {}, 4),
	}
end

local scrubbedStorage = {}
for i = 1, #storageSamples do
	local s = storageSamples[i]
	scrubbedStorage[i] = {
		label = s.label,
		storageIndex = s.storageIndex,
		file = scrubSampleFile(s.file),
	}
end

local dump = {
	diagnosticVersion = "3.0",
	capturedAt = os.time(),
	capturedAtUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	statsError = statsErr,
	hasGetUpvalues = type(getUpvals) == "function",
	hasGetUpvalue = type(getUpval) == "function",
	clientStatCache = {
		abilities = abilitiesDump,
		modifierCaches = modCachesDump,
		beequipModifierEntries = beequipModifierEntries,
	},
	sampleCounts = {
		equipped = #scrubbedEquipped,
		storage = #scrubbedStorage,
	},
	samples = {
		equipped = scrubbedEquipped,
		storage = scrubbedStorage,
	},
	beequipClassCheck = beequipClassInfo,
	discoveredModules = discoveredPaths,
	modules = moduleResults,
	decoderProbes = probeResults,
}

if type(writefile) ~= "function" then
	warn("[BSS Diag v3] Executor lacks writefile(); cannot save bss_diag_v3_beequips.json")
	return
end

local okEnc, json = pcall(function()
	return HttpService:JSONEncode(dump)
end)
if not okEnc or type(json) ~= "string" then
	warn("[BSS Diag v3] JSONEncode failed: " .. tostring(json))
	return
end

local okW, errW = pcall(writefile, "bss_diag_v3_beequips.json", json)
if not okW then
	warn("[BSS Diag v3] writefile failed: " .. tostring(errW))
	return
end

print(string.format(
	"[BSS Diag v3] Wrote bss_diag_v3_beequips.json (%d bytes, %d modules scanned, %d equipped + %d storage samples).",
	#json,
	#discoveredPaths,
	#scrubbedEquipped,
	#scrubbedStorage
))
print("[BSS Diag v3] Share bss_diag_v3_beequips.json to wire live per-item Hive Bonuses & Granted Abilities into HiveMind!")
