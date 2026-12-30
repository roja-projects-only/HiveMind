-- tools/bss_diagnostic_v3_beequips.lua
-- Standalone 100% READ-ONLY Diagnostic v3.1 probe for Bee Swarm Simulator (Delta / Roblox Lua 5.1).
-- NOT bundled into main.lua. Safe to execute directly in any Roblox executor.
--
-- Purpose:
--   Test ReplicatedStorage.Beequips.BeequipFile.FromData(clone) and capture exact
--   return shapes for:
--     - inst:GenerateModifiers() (all return values)
--     - inst:GetAbilitiesForBee(beeType)
--     - inst:GetQuality()
--     - inst:GetDisplayName(), inst:GetWaxHistory(), inst:GetTotalUpgradeCount()
--     - Any newly attached fields on the cloned BeequipFile instance
--
-- Safety:
--   - Works exclusively on deep-cloned plain tables; NEVER mutates ClientStatCache.
--   - UserId is scrubbed to 0 in all serialized output IDs.
--   - Zero gameplay remotes, hooks, or mutations.
--
-- Output: bss_diag_v3_beequips.json (via writefile)

local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local getUpval = (debug and debug.getupvalue) or getupvalue

local function deepClonePlain(val, seen)
	local t = type(val)
	if t ~= "table" then
		return val
	end
	local s = seen or {}
	if s[val] then
		return nil
	end
	s[val] = true
	local out = {}
	for k, v in pairs(val) do
		if type(v) ~= "function" then
			out[k] = deepClonePlain(v, s)
		end
	end
	s[val] = nil
	return out
end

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
	if t == "EnumItem" then
		return "[Enum] " .. tostring(val)
	end
	if t ~= "table" then
		return "[" .. tostring(t) .. "] " .. tostring(val)
	end

	local limit = maxDepth or 8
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
	local copy = sanitize(fileTbl, 0, {}, 6)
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

print("[BSS Diag v3.1] Reading ClientStatCache...")
local stats, statsErr = readClientStatCache()

-- Require ReplicatedStorage.Beequips & BeequipFile
local bqRootInst = getChildPath(RS, { "Beequips" })
local bqRootOk, bqRootMod = false, nil
if bqRootInst and bqRootInst:IsA("ModuleScript") then
	bqRootOk, bqRootMod = pcall(require, bqRootInst)
end

local bfInst = getChildPath(RS, { "Beequips", "BeequipFile" })
local bfOk, BF = false, nil
if bfInst and bfInst:IsA("ModuleScript") then
	bfOk, BF = pcall(require, bfInst)
end

if not bfOk or type(BF) ~= "table" then
	warn("[BSS Diag v3.1] Failed to require BeequipFile: " .. tostring(BF))
end

local function probeFile(rawFile, meta)
	local clone = deepClonePlain(rawFile)
	local origKeys = {}
	if type(clone) == "table" then
		for k in pairs(clone) do
			origKeys[tostring(k)] = true
		end
	end

	local out = {
		label = meta.label,
		location = meta.location,
		slot = meta.slot,
		caseIndex = meta.caseIndex,
		storageIndex = meta.storageIndex,
		beeType = meta.beeType,
		beeMods = sanitize(meta.beeMods, 0, {}, 5),
		rawFile = scrubSampleFile(rawFile),
	}

	if not bfOk or type(BF) ~= "table" then
		out.error = "BeequipFile unavailable"
		return out
	end

	local inst = nil
	local fromErr = nil
	local okDot, resDot = pcall(BF.FromData, clone)
	if okDot and type(resDot) == "table" then
		inst = resDot
		out.fromDataCall = "dot"
	else
		fromErr = tostring(resDot)
		local okCol, resCol = pcall(BF.FromData, BF, clone)
		if okCol and type(resCol) == "table" then
			inst = resCol
			out.fromDataCall = "colon"
		else
			out.fromDataError = fromErr .. " | " .. tostring(resCol)
			return out
		end
	end

	-- Call GenerateModifiers() and preserve ALL return values
	if type(inst.GenerateModifiers) == "function" then
		local gm = { pcall(inst.GenerateModifiers, inst) }
		local gmOk = gm[1]
		local returns = {}
		local returnCount = #gm - 1
		if gmOk then
			for i = 2, #gm do
				returns[i - 1] = sanitize(gm[i], 0, {}, 8)
			end
		end
		out.generateModifiers = {
			ok = gmOk,
			returnCount = returnCount,
			error = (not gmOk) and tostring(gm[2]) or nil,
			returns = returns,
		}
	end

	-- Capture extra fields added onto inst after FromData / GenerateModifiers
	local addedFields = {}
	for k, v in pairs(inst) do
		local ks = tostring(k)
		if not origKeys[ks] and type(v) ~= "function" then
			addedFields[ks] = sanitize(v, 0, {}, 6)
		end
	end
	out.addedFields = addedFields

	-- Call GetAbilitiesForBee with the wearing bee (or "Basic" for storage/case)
	local targetBee = meta.beeType or "Basic"
	if type(inst.GetAbilitiesForBee) == "function" then
		local ab = { pcall(inst.GetAbilitiesForBee, inst, targetBee) }
		local abReturns = {}
		if ab[1] then
			for i = 2, #ab do
				abReturns[i - 1] = sanitize(ab[i], 0, {}, 6)
			end
		end
		out.getAbilitiesForBee = {
			ok = ab[1],
			beeType = targetBee,
			returnCount = #ab - 1,
			error = (not ab[1]) and tostring(ab[2]) or nil,
			returns = abReturns,
		}
	end

	-- Scalar/metadata getters
	local scalarGetters = { "GetQuality", "GetDisplayName", "GetWaxUseCount", "GetTotalUpgradeCount", "GetWaxHistory" }
	local scalars = {}
	for i = 1, #scalarGetters do
		local gn = scalarGetters[i]
		if type(inst[gn]) == "function" then
			local okG, valG = pcall(inst[gn], inst)
			if okG then
				scalars[gn] = sanitize(valG, 0, {}, 5)
			else
				scalars[gn] = "[err] " .. tostring(valG)
			end
		end
	end
	out.getters = scalars

	-- Also capture GetIDString with UserId scrubbed
	if type(inst.GetIDString) == "function" then
		local okId, idStr = pcall(inst.GetIDString, inst)
		if okId and type(idStr) == "string" then
			out.idSuffix = string.gsub(idStr, "^%d+:", "0:")
		end
	end

	return out
end

local PRIORITY = {
	["Bead Lizard"] = true,
	["Reindeer Antlers"] = true,
	["Snowglobe"] = true,
	["Elf Cap"] = true,
	["Pinecone"] = true,
	["Snow Tiara"] = true,
	["Beesmas Tree Hat"] = true,
	["Candy Ring"] = true,
	["Beret"] = true,
	["Pink Shades"] = true,
	["Bubble Light"] = true,
}

local equippedOut = {}
local caseUnassignedOut = {}
local storageOut = {}

if type(stats) == "table" then
	-- 1. ALL equipped beequips from Honeycomb
	local hc = stats.Honeycomb
	if type(hc) == "table" then
		for x = 1, 5 do
			local col = hc["x" .. tostring(x)]
			if type(col) == "table" then
				for y = 1, 10 do
					local cell = col["y" .. tostring(y)]
					if type(cell) == "table" and type(cell.Equips) == "table" then
						for _, eq in pairs(cell.Equips) do
							if type(eq) == "table" and eq.T then
								equippedOut[#equippedOut + 1] = probeFile(eq, {
									label = tostring(eq.T) .. "@x" .. tostring(x) .. "y" .. tostring(y),
									location = "assigned",
									slot = { x = x, y = y },
									beeType = cell.Type and tostring(cell.Type) or nil,
									beeMods = cell.BeequipMods,
								})
							end
						end
					end
				end
			end
		end
	end

	local bq = stats.Beequips
	if type(bq) == "table" then
		-- 2. ALL unassigned Case beequips
		if type(bq.Case) == "table" then
			for idx, entry in pairs(bq.Case) do
				if type(entry) == "table" and entry.BX == nil and entry.BY == nil then
					local fileTbl = (type(entry.File) == "table") and entry.File or (entry.T and entry or nil)
					if type(fileTbl) == "table" and fileTbl.T then
						caseUnassignedOut[#caseUnassignedOut + 1] = probeFile(fileTbl, {
							label = tostring(fileTbl.T) .. "@case" .. tostring(idx),
							location = "case_unassigned",
							caseIndex = idx,
							beeType = nil,
							beeMods = nil,
						})
					end
				end
			end
		end

		-- 3. Up to 10 Storage beequips (prioritizing key types)
		if type(bq.Storage) == "table" then
			local prioList = {}
			local otherList = {}
			for idx, item in pairs(bq.Storage) do
				if type(item) == "table" and item.T then
					local rec = { idx = idx, item = item }
					if PRIORITY[tostring(item.T)] then
						prioList[#prioList + 1] = rec
					else
						otherList[#otherList + 1] = rec
					end
				end
			end
			for i = 1, #prioList do
				if #storageOut >= 10 then
					break
				end
				local r = prioList[i]
				storageOut[#storageOut + 1] = probeFile(r.item, {
					label = tostring(r.item.T) .. "@storage" .. tostring(r.idx),
					location = "storage",
					storageIndex = r.idx,
					beeType = nil,
					beeMods = nil,
				})
			end
			for i = 1, #otherList do
				if #storageOut >= 10 then
					break
				end
				local r = otherList[i]
				storageOut[#storageOut + 1] = probeFile(r.item, {
					label = tostring(r.item.T) .. "@storage" .. tostring(r.idx),
					location = "storage",
					storageIndex = r.idx,
					beeType = nil,
					beeMods = nil,
				})
			end
		end
	end
end

-- Concise ClientStatCache summary
local bqModEntries = {}
if type(stats) == "table" and type(stats.Modifiers) == "table" then
	local seen = {}
	local function walkMods(node, path)
		if type(node) ~= "table" or seen[node] or #bqModEntries >= 60 then
			return
		end
		seen[node] = true
		if node.Src == "Beequip" then
			bqModEntries[#bqModEntries + 1] = {
				path = path,
				fields = sanitize(node, 0, {}, 4),
			}
			return
		end
		for k, v in pairs(node) do
			if type(v) == "table" then
				local nextPath = path == "" and tostring(k) or (path .. "." .. tostring(k))
				walkMods(v, nextPath)
			end
		end
	end
	walkMods(stats.Modifiers, "")
end

local dump = {
	diagnosticVersion = "3.1",
	capturedAt = os.time(),
	capturedAtUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"),
	statsError = statsErr,
	beequipRootRequireOk = bqRootOk,
	beequipFileRequireOk = bfOk,
	beequipFileKeys = (bfOk and type(BF) == "table") and sortedKeys(BF) or {},
	counts = {
		equipped = #equippedOut,
		caseUnassigned = #caseUnassignedOut,
		storage = #storageOut,
		beequipModifierEntries = #bqModEntries,
	},
	equipped = equippedOut,
	caseUnassigned = caseUnassignedOut,
	storage = storageOut,
	clientStatCacheSummary = {
		hasAbilities = (type(stats) == "table" and stats.Abilities ~= nil) or false,
		modifierCacheKeys = (type(stats) == "table" and type(stats.ModifierCaches) == "table") and sortedKeys(stats.ModifierCaches) or {},
		beequipModifierEntries = bqModEntries,
	},
}

if type(writefile) ~= "function" then
	warn("[BSS Diag v3.1] Executor lacks writefile(); cannot save bss_diag_v3_beequips.json")
	return
end

local okEnc, json = pcall(function()
	return HttpService:JSONEncode(dump)
end)
if not okEnc or type(json) ~= "string" then
	warn("[BSS Diag v3.1] JSONEncode failed: " .. tostring(json))
	return
end

local okW, errW = pcall(writefile, "bss_diag_v3_beequips.json", json)
if not okW then
	warn("[BSS Diag v3.1] writefile failed: " .. tostring(errW))
	return
end

print(string.format(
	"[BSS Diag v3.1] Wrote bss_diag_v3_beequips.json (%d bytes: %d equipped, %d case, %d storage). Share this file to finalize Stage 4B!",
	#json,
	#equippedOut,
	#caseUnassignedOut,
	#storageOut
))
