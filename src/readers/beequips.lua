-- readers/beequips.lua — Read-only BeequipFile resolver for per-item bee stats, hive bonuses & granted abilities.
local G = _G.BlueHiveSync
local RS = G.Services.RS
local U = G.Util

local R = {}

local function deepClone(val, seen)
	if type(val) ~= "table" then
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
			out[k] = deepClone(v, s)
		end
	end
	s[val] = nil
	return out
end

local function isFiniteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function formatId(ids)
	if type(ids) ~= "table" then
		return nil
	end
	local parts = {}
	local n = 0
	for k in pairs(ids) do
		if type(k) == "number" and k >= 1 and math.floor(k) == k then
			if k > n then
				n = k
			end
		end
	end
	for i = 1, n do
		local v = ids[i]
		if v ~= nil and tostring(v) ~= "" then
			parts[#parts + 1] = tostring(v)
		end
	end
	if #parts == 0 then
		return nil
	end
	return table.concat(parts, ":")
end

local function getBeequipFileMod()
	if G.Mods and G.Mods.BeequipFile then
		return G.Mods.BeequipFile
	end
	local bqRoot = RS:FindFirstChild("Beequips")
	if not bqRoot then
		return nil
	end
	if bqRoot:IsA("ModuleScript") then
		pcall(require, bqRoot)
	end
	local bfInst = bqRoot:FindFirstChild("BeequipFile")
	if not bfInst or not bfInst:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, bfInst)
	if ok and type(mod) == "table" then
		G.Mods = G.Mods or {}
		G.Mods.BeequipFile = mod
		return mod
	end
	return nil
end

local function normalizeBeeMods(rawMods)
	if type(rawMods) ~= "table" then
		return nil
	end
	local out = {}
	local hasAny = false
	for _, entry in pairs(rawMods) do
		if type(entry) == "table" and entry.Stat ~= nil and isFiniteNumber(entry.Value) then
			out[tostring(entry.Stat)] = entry.Value
			hasAny = true
		end
	end
	if not hasAny then
		return nil
	end
	return out
end

local function normalizeHiveBonuses(rawBonuses)
	local out = {}
	if type(rawBonuses) == "table" then
		for i = 1, #rawBonuses do
			local b = rawBonuses[i]
			if type(b) == "table" and b.Type ~= nil and isFiniteNumber(b.Value) then
				local rec = {
					Type = tostring(b.Type),
					Value = b.Value,
				}
				if b.Op ~= nil then
					rec.Op = tostring(b.Op)
				end
				if isFiniteNumber(b.FromUpgrade) then
					rec.FromUpgrade = b.FromUpgrade
				end
				if isFiniteNumber(b.UpgradeValue) then
					rec.UpgradeValue = b.UpgradeValue
				end
				if type(b.Params) == "table" then
					local cleanParams = {}
					local hasP = false
					for pk, pv in pairs(b.Params) do
						local pt = type(pv)
						if pt == "string" or pt == "number" or pt == "boolean" then
							cleanParams[tostring(pk)] = pv
							hasP = true
						end
					end
					if hasP then
						rec.Params = cleanParams
					end
				end
				out[#out + 1] = rec
			end
		end
	end
	return U.arr(out)
end

local function collectAbilityNames(src, out, seen)
	if type(src) == "string" then
		local s = U.trim(src)
		if s ~= "" and not seen[s] then
			seen[s] = true
			out[#out + 1] = s
		end
		return
	end
	if type(src) ~= "table" then
		return
	end
	for k, v in pairs(src) do
		local name = nil
		if type(v) == "string" then
			name = v
		elseif type(v) == "table" then
			local cand = v.Name or v.Ability or v.BeeAbility or v.Type
			if type(cand) == "string" then
				name = cand
			end
		elseif v == true and type(k) == "string" then
			name = k
		end
		if name then
			local s = U.trim(name)
			if s ~= "" and not seen[s] then
				seen[s] = true
				out[#out + 1] = s
			end
		end
	end
end

local function normalizeAbilities(rawAbilities, methodAbilities)
	local out = {}
	local seen = {}
	collectAbilityNames(rawAbilities, out, seen)
	collectAbilityNames(methodAbilities, out, seen)
	table.sort(out)
	return U.arr(out)
end

local function resolveOne(BF, rawFile, beeType)
	if type(rawFile) ~= "table" or not rawFile.T then
		return nil
	end
	local clone = deepClone(rawFile)
	local okF, inst = pcall(BF.FromData, clone)
	if not okF or type(inst) ~= "table" then
		okF, inst = pcall(BF.FromData, BF, clone)
	end
	if not okF or type(inst) ~= "table" then
		return nil
	end

	local rawBeeMods, rawHiveBonuses, rawAbilities = nil, nil, nil
	if type(inst.GenerateModifiers) == "function" then
		local okG, r1, r2, r3 = pcall(inst.GenerateModifiers, inst)
		if okG then
			rawBeeMods = r1
			rawHiveBonuses = r2
			rawAbilities = r3
		end
	end

	local methodAbilities = nil
	if type(inst.GetAbilitiesForBee) == "function" then
		local targetBee = (type(beeType) == "string" and beeType ~= "") and beeType or "Basic"
		local okA, ab = pcall(inst.GetAbilitiesForBee, inst, targetBee)
		if okA then
			methodAbilities = ab
		end
	end

	local entry = {
		hiveBonuses = normalizeHiveBonuses(rawHiveBonuses),
		abilities = normalizeAbilities(rawAbilities, methodAbilities),
	}
	local beeStats = normalizeBeeMods(rawBeeMods)
	if beeStats then
		entry.beeStats = beeStats
	end
	if type(inst.GetQuality) == "function" then
		local okQ, q = pcall(inst.GetQuality, inst)
		if okQ and isFiniteNumber(q) then
			entry.quality = q
		end
	end
	return entry
end

function R.resolveAll(stats)
	if type(stats) ~= "table" then
		return nil
	end
	local BF = getBeequipFileMod()
	if not BF or type(BF.FromData) ~= "function" then
		return nil
	end

	local resolved = {}
	local count = 0

	local function record(rawFile, fallbackKey, beeType)
		local entry = resolveOne(BF, rawFile, beeType)
		if not entry then
			return
		end
		local key = formatId(rawFile and rawFile.IDs) or fallbackKey
		if key then
			resolved[key] = entry
			count = count + 1
		end
	end

	-- 1. Equipped beequips from Honeycomb
	local hc = stats.Honeycomb
	if type(hc) == "table" then
		for x = 1, 5 do
			local col = hc["x" .. tostring(x)]
			if type(col) == "table" then
				for y = 1, 10 do
					local cell = col["y" .. tostring(y)]
					if type(cell) == "table" and type(cell.Equips) == "table" then
						local beeType = cell.Type and tostring(cell.Type) or nil
						for _, eq in pairs(cell.Equips) do
							if type(eq) == "table" and eq.T then
								record(eq, "slot:" .. tostring(x) .. "," .. tostring(y), beeType)
							end
						end
					end
				end
			end
		end
	end

	local bq = stats.Beequips
	if type(bq) == "table" then
		-- 2. Unassigned Case beequips
		if type(bq.Case) == "table" then
			for idx, caseEntry in pairs(bq.Case) do
				if type(caseEntry) == "table" and caseEntry.BX == nil and caseEntry.BY == nil then
					local ft = (type(caseEntry.File) == "table") and caseEntry.File or (caseEntry.T and caseEntry or nil)
					if type(ft) == "table" and ft.T then
						record(ft, "case:" .. tostring(idx), nil)
					end
				end
			end
		end

		-- 3. Storage beequips
		if type(bq.Storage) == "table" then
			for idx, item in pairs(bq.Storage) do
				if type(item) == "table" and item.T then
					record(item, "storage:" .. tostring(idx), nil)
				end
			end
		end
	end

	if count == 0 then
		return nil
	end
	return resolved
end

G.Readers = G.Readers or {}
G.Readers.Beequips = R
return R
