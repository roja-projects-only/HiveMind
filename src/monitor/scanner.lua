-- monitor/scanner.lua — Workspace honeycomb scanner for VIP Server Monitor.
local G = _G.BlueHiveSync

local Scanner = {}

Scanner.HIVE_SIZE_X = 5
Scanner.HIVE_SIZE_Y = 10
Scanner.MAX_SLOTS = 50

function Scanner.IsCellGifted(cell)
	-- Method 1: Gifted BoolValue / marker child
	local giftedVal = cell:FindFirstChild("Gifted")
		or cell:FindFirstChild("IsGifted")
		or cell:FindFirstChild("CellGifted")
	if giftedVal then
		if giftedVal:IsA("BoolValue") then
			return giftedVal.Value
		else
			return true
		end
	end

	-- Method 2: Backplate material (Neon / ForceField on gifted cells)
	local backplate = cell:FindFirstChild("Backplate")
	if backplate then
		if backplate.Material == Enum.Material.Neon or backplate.Material == Enum.Material.ForceField then
			return true
		end
	end

	-- Method 3: ParticleEmitter sparkles
	local descs = cell:GetDescendants()
	for i = 1, #descs do
		local desc = descs[i]
		if desc:IsA("ParticleEmitter") then
			local name = string.lower(desc.Name)
			if string.find(name, "gifted", 1, true)
				or string.find(name, "sparkle", 1, true)
				or string.find(name, "star", 1, true)
			then
				return true
			end
		end
	end

	-- Method 4: Child part named Star / Gifted
	local kids = cell:GetChildren()
	for i = 1, #kids do
		local lowerName = string.lower(kids[i].Name)
		if string.find(lowerName, "star", 1, true) or string.find(lowerName, "gifted", 1, true) then
			return true
		end
	end

	return false
end

function Scanner.ExtractLevelFromCell(cell)
	-- Method 1: Known level value names directly on cell
	local possibleNames = { "BeeLvl", "BeeLevel", "Level", "Lvl", "CellLevel" }
	for i = 1, #possibleNames do
		local val = cell:FindFirstChild(possibleNames[i])
		if val then
			if val:IsA("IntValue") or val:IsA("NumberValue") then
				if val.Value and val.Value >= 1 then
					return val.Value
				end
			elseif val:IsA("StringValue") then
				local num = tonumber(val.Value)
				if num and num >= 1 then
					return num
				end
			end
		end
	end

	-- Method 2: IntValue / NumberValue children with level-like names
	local kids = cell:GetChildren()
	for i = 1, #kids do
		local child = kids[i]
		if child:IsA("IntValue") or child:IsA("NumberValue") then
			local val = child.Value
			if val and val >= 1 and val <= 25 then
				local lowerName = string.lower(child.Name)
				if string.find(lowerName, "lvl", 1, true) or string.find(lowerName, "level", 1, true) then
					return val
				end
			end
		end
	end

	-- Method 3: TextLabel descendants containing numbers 1..25
	local descs = cell:GetDescendants()
	for i = 1, #descs do
		local descendant = descs[i]
		if descendant:IsA("TextLabel") then
			local text = descendant.Text
			if text then
				local num = tonumber(text)
				if num and num >= 1 and num <= 25 then
					return num
				end
			end
		end
	end

	-- Method 4: Backplate descendant TextLabels
	local backplate = cell:FindFirstChild("Backplate")
	if backplate then
		local bpDescs = backplate:GetDescendants()
		for i = 1, #bpDescs do
			local child = bpDescs[i]
			if child:IsA("TextLabel") and child.Text then
				local num = tonumber(child.Text)
				if num and num >= 1 and num <= 25 then
					return num
				end
			end
		end
	end

	return 1
end

function Scanner.ScanHoneycomb(honeycomb)
	local playerRef = honeycomb:FindFirstChild("PlayerRef") or honeycomb:FindFirstChild("Owner")
	local playerName = nil
	local playerId = 0

	if playerRef and playerRef:IsA("ObjectValue") and playerRef.Value then
		if playerRef.Value:IsA("Player") then
			playerName = playerRef.Value.Name
			playerId = playerRef.Value.UserId
		end
	end

	if not playerName then
		return nil
	end

	local cellsFolder = honeycomb:FindFirstChild("Cells")
	if not cellsFolder then
		return nil
	end

	local hiveData = {
		playerName = playerName,
		playerId = playerId,
		totalBees = 0,
		unlockedSlots = 0,
		bees = {},
		levelSum = 0,
		giftedCount = 0,
		levelCounts = {},
		grid = {},
		avgLevel = 0,
	}

	for x = 1, Scanner.HIVE_SIZE_X do
		hiveData.grid[x] = {}
		for y = 1, Scanner.HIVE_SIZE_Y do
			hiveData.grid[x][y] = nil
		end
	end

	local cells = cellsFolder:GetChildren()
	for i = 1, #cells do
		local cell = cells[i]
		local cxStr, cyStr = string.match(cell.Name, "C(%d+),(%d+)")
		local cellX = tonumber(cxStr)
		local cellY = tonumber(cyStr)

		if not cellX then
			local cellXVal = cell:FindFirstChild("CellX")
			local cellYVal = cell:FindFirstChild("CellY")
			if cellXVal and cellYVal then
				cellX = cellXVal.Value
				cellY = cellYVal.Value
			end
		end

		local cellLocked = cell:FindFirstChild("CellLocked")
		if cellLocked and not cellLocked.Value then
			hiveData.unlockedSlots = hiveData.unlockedSlots + 1
		end

		local cellType = cell:FindFirstChild("CellType")
		if cellType and cellType.Value and cellType.Value ~= "Empty" then
			hiveData.totalBees = hiveData.totalBees + 1

			local beeTypeName = string.gsub(cellType.Value, "Bee$", "")
			local level = Scanner.ExtractLevelFromCell(cell)
			local isGifted = Scanner.IsCellGifted(cell)

			hiveData.levelCounts[level] = (hiveData.levelCounts[level] or 0) + 1
			if isGifted then
				hiveData.giftedCount = hiveData.giftedCount + 1
			end
			hiveData.levelSum = hiveData.levelSum + level

			local beeInfo = {
				type = beeTypeName,
				cellType = cellType.Value,
				level = level,
				gifted = isGifted,
				x = cellX,
				y = cellY,
			}

			hiveData.bees[#hiveData.bees + 1] = beeInfo

			if cellX and cellY
				and cellX >= 1 and cellX <= Scanner.HIVE_SIZE_X
				and cellY >= 1 and cellY <= Scanner.HIVE_SIZE_Y
			then
				hiveData.grid[cellX][cellY] = beeInfo
			end
		end
	end

	if hiveData.totalBees > 0 then
		hiveData.avgLevel = hiveData.levelSum / hiveData.totalBees
	end

	return hiveData
end

function Scanner.ScanAllHives()
	local results = {}
	local honeycombs = workspace:FindFirstChild("Honeycombs")
	if not honeycombs then
		return results
	end

	local children = honeycombs:GetChildren()
	for i = 1, #children do
		local hiveData = Scanner.ScanHoneycomb(children[i])
		if hiveData then
			results[hiveData.playerName] = hiveData
		end
	end

	return results
end

function Scanner.CheckRequirements(hiveData)
	local m = G.Config.monitor
	local minBees = m.minBeesRequired or 45
	local minLevel = m.minimumLevel or 17
	local reqPct = m.requiredPercent or 0.80

	local result = {
		passes = false,
		reason = "",
		beesAtLevel = 0,
		percentAtLevel = 0,
		details = {},
	}

	if hiveData.totalBees < minBees then
		result.reason = string.format("Not enough bees (%d/%d required)", hiveData.totalBees, minBees)
		result.passes = false
		result.percentAtLevel = 0
		result.details = {
			totalBees = hiveData.totalBees,
			beesAtLevel = 0,
			percentAtLevel = 0,
			avgLevel = hiveData.avgLevel,
			giftedCount = hiveData.giftedCount,
		}
		return result
	end

	local beesAtOrAbove = 0
	for level, count in pairs(hiveData.levelCounts) do
		if level >= minLevel then
			beesAtOrAbove = beesAtOrAbove + count
		end
	end

	result.beesAtLevel = beesAtOrAbove
	result.percentAtLevel = beesAtOrAbove / hiveData.totalBees

	if result.percentAtLevel >= reqPct then
		result.passes = true
		result.reason = string.format(
			"%.1f%% bees at LVL %d+ (%.1f%% required)",
			result.percentAtLevel * 100,
			minLevel,
			reqPct * 100
		)
	else
		result.passes = false
		result.reason = string.format(
			"Only %.1f%% bees at LVL %d+ (%.1f%% required)",
			result.percentAtLevel * 100,
			minLevel,
			reqPct * 100
		)
	end

	result.details = {
		totalBees = hiveData.totalBees,
		beesAtLevel = beesAtOrAbove,
		percentAtLevel = result.percentAtLevel,
		avgLevel = hiveData.avgLevel,
		giftedCount = hiveData.giftedCount,
	}

	return result
end

G.Monitor.Scanner = Scanner
return Scanner
