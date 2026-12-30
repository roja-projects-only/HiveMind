print("[BSS Diag v3.1] Starting...")

local okMain, errMain = pcall(function()
	local RS = game:GetService("ReplicatedStorage")
	local HttpService = game:GetService("HttpService")
	local getUpval = (debug and debug.getupvalue) or getupvalue

	local function deepClone(v, seen)
		if type(v) ~= "table" then return v end
		seen = seen or {}
		if seen[v] then return nil end
		seen[v] = true
		local out = {}
		for k, val in pairs(v) do
			if type(val) ~= "function" then
				out[k] = deepClone(val, seen)
			end
		end
		seen[v] = nil
		return out
	end

	local function sanitize(v, d, seen)
		local t = (typeof and typeof(v)) or type(v)
		if t == "nil" or t == "boolean" or t == "string" then return v end
		if t == "number" then
			if v ~= v or v == math.huge or v == -math.huge then return tostring(v) end
			return v
		end
		if t ~= "table" then return "[" .. tostring(t) .. "] " .. tostring(v) end
		if d >= 7 then return "[maxDepth]" end
		if seen[v] then return "[circular]" end
		seen[v] = true
		local isArr, cnt, maxI = true, 0, 0
		for k in pairs(v) do
			cnt = cnt + 1
			if type(k) == "number" and k >= 1 and math.floor(k) == k then
				if k > maxI then maxI = k end
			else
				isArr = false
			end
		end
		local out = {}
		if isArr and cnt > 0 and maxI == cnt then
			for i = 1, math.min(cnt, 60) do out[i] = sanitize(v[i], d + 1, seen) end
		else
			local i = 0
			for k, val in pairs(v) do
				if type(val) ~= "function" then
					i = i + 1
					if i > 80 then out["_truncated"] = true; break end
					out[tostring(k)] = sanitize(val, d + 1, seen)
				end
			end
		end
		seen[v] = nil
		return out
	end

	local function scrubFile(f)
		local c = sanitize(f, 0, {})
		if type(c) == "table" and type(c.IDs) == "table" then c.IDs[1] = 0 end
		return c
	end

	local function getStats()
		local mod = RS:FindFirstChild("ClientStatCache")
		if not mod then return nil, "ClientStatCache missing" end
		local okR, csc = pcall(require, mod)
		if not okR or type(csc) ~= "table" then return nil, "require CSC failed" end
		if type(csc.Get) == "function" and type(getUpval) == "function" then
			local okU, a, b = pcall(getUpval, csc.Get, 1)
			if okU then
				if type(a) == "table" then return a end
				if type(b) == "table" then return b end
			end
		end
		if type(csc.Get) == "function" then
			local okG, r = pcall(function() return csc:Get() end)
			if okG and type(r) == "table" then return r end
		end
		return nil, "CSC table unavailable"
	end

	local stats, statsErr = getStats()
	if not stats then
		warn("[BSS Diag v3.1] Stats error: " .. tostring(statsErr))
		return
	end

	local bqFolder = RS:FindFirstChild("Beequips")
	if bqFolder and bqFolder:IsA("ModuleScript") then pcall(require, bqFolder) end
	local bfMod = bqFolder and bqFolder:FindFirstChild("BeequipFile")
	local bfOk, BF = false, nil
	if bfMod then bfOk, BF = pcall(require, bfMod) end
	print("[BSS Diag v3.1] BeequipFile ok=" .. tostring(bfOk))

	local function probe(raw, meta)
		local res = {
			label = meta.label,
			location = meta.location,
			slot = meta.slot,
			caseIndex = meta.caseIndex,
			storageIndex = meta.storageIndex,
			beeType = meta.beeType,
			beeMods = sanitize(meta.beeMods, 0, {}),
			rawFile = scrubFile(raw),
		}
		if not bfOk or type(BF) ~= "table" then
			res.error = tostring(BF)
			return res
		end
		local clone = deepClone(raw)
		local okF, inst = pcall(BF.FromData, clone)
		if not okF or type(inst) ~= "table" then
			okF, inst = pcall(BF.FromData, BF, clone)
		end
		if not okF or type(inst) ~= "table" then
			res.fromDataError = tostring(inst)
			return res
		end
		if type(inst.GenerateModifiers) == "function" then
			local gm = { pcall(inst.GenerateModifiers, inst) }
			local rets = {}
			if gm[1] then
				for i = 2, #gm do rets[i - 1] = sanitize(gm[i], 0, {}) end
			end
			res.generateModifiers = {
				ok = gm[1],
				returnCount = #gm - 1,
				error = (not gm[1]) and tostring(gm[2]) or nil,
				returns = rets,
			}
		end
		local bee = meta.beeType or "Basic"
		if type(inst.GetAbilitiesForBee) == "function" then
			local ab = { pcall(inst.GetAbilitiesForBee, inst, bee) }
			local rets = {}
			if ab[1] then
				for i = 2, #ab do rets[i - 1] = sanitize(ab[i], 0, {}) end
			end
			res.getAbilitiesForBee = { ok = ab[1], beeType = bee, returns = rets, error = (not ab[1]) and tostring(ab[2]) or nil }
		end
		if type(inst.GetQuality) == "function" then
			local okQ, q = pcall(inst.GetQuality, inst)
			if okQ then res.quality = q end
		end
		return res
	end

	local PRIO = {
		["Bead Lizard"] = true, ["Reindeer Antlers"] = true, ["Snowglobe"] = true,
		["Elf Cap"] = true, ["Pinecone"] = true, ["Snow Tiara"] = true,
		["Beesmas Tree Hat"] = true, ["Candy Ring"] = true, ["Beret"] = true,
		["Bubble Light"] = true,
	}

	local equipped, caseUn, storage = {}, {}, {}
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
								equipped[#equipped + 1] = probe(eq, {
									label = tostring(eq.T) .. "@x" .. x .. "y" .. y,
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
		if type(bq.Case) == "table" then
			for idx, entry in pairs(bq.Case) do
				if type(entry) == "table" and entry.BX == nil and entry.BY == nil then
					local ft = (type(entry.File) == "table") and entry.File or (entry.T and entry or nil)
					if type(ft) == "table" and ft.T then
						caseUn[#caseUn + 1] = probe(ft, { label = tostring(ft.T) .. "@case" .. tostring(idx), location = "case_unassigned", caseIndex = idx })
					end
				end
			end
		end
		if type(bq.Storage) == "table" then
			local pList, oList = {}, {}
			for idx, item in pairs(bq.Storage) do
				if type(item) == "table" and item.T then
					local rec = { idx = idx, item = item }
					if PRIO[tostring(item.T)] then pList[#pList + 1] = rec else oList[#oList + 1] = rec end
				end
			end
			for i = 1, #pList do
				if #storage >= 8 then break end
				storage[#storage + 1] = probe(pList[i].item, { label = tostring(pList[i].item.T) .. "@stor" .. tostring(pList[i].idx), location = "storage", storageIndex = pList[i].idx })
			end
			for i = 1, #oList do
				if #storage >= 8 then break end
				storage[#storage + 1] = probe(oList[i].item, { label = tostring(oList[i].item.T) .. "@stor" .. tostring(oList[i].idx), location = "storage", storageIndex = oList[i].idx })
			end
		end
	end

	if equipped[1] then
		local gm = equipped[1].generateModifiers
		local keyList = {}
		if gm and gm.ok and type(gm.returns[1]) == "table" then
			for k in pairs(gm.returns[1]) do keyList[#keyList + 1] = tostring(k) end
		end
		print("[BSS Diag v3.1] Sample1=" .. tostring(equipped[1].label) .. " gmOk=" .. tostring(gm and gm.ok) .. " retCnt=" .. tostring(gm and gm.returnCount) .. " keys=" .. table.concat(keyList, ","))
	end

	local out = {
		diagnosticVersion = "3.1",
		capturedAt = os.time(),
		beequipFileRequireOk = bfOk,
		counts = { equipped = #equipped, caseUnassigned = #caseUn, storage = #storage },
		equipped = equipped,
		caseUnassigned = caseUn,
		storage = storage,
	}

	if type(writefile) ~= "function" then
		warn("[BSS Diag v3.1] writefile() missing")
		return
	end
	local json = HttpService:JSONEncode(out)
	writefile("bss_diag_v3_beequips_v31.json", json)
	print("[BSS Diag v3.1] Wrote bss_diag_v3_beequips_v31.json (" .. tostring(#json) .. " bytes, " .. tostring(#equipped) .. " eq, " .. tostring(#caseUn) .. " case, " .. tostring(#storage) .. " stor)")
end)

if not okMain then
	warn("[BSS Diag v3.1] FATAL: " .. tostring(errMain))
end
