-- tools/bss_telemetry_probe.lua
-- Standalone 100% READ-ONLY live telemetry probe for Bee Swarm Simulator (Delta / Roblox Lua 5.1).
-- NOT bundled into main.lua. Safe to execute while your macro farms normally.
--
-- Default duration: _G.BSSProbeSeconds or 90 seconds.
-- To stop early: call _G.__BssTelemetryProbeStop()
-- Output: bss_telemetry_probe.json via writefile()
--
-- Strictly read-only: passive .OnClientEvent listeners and direct table/instance reads only.
-- Zero remote sends, zero hooks, zero gameplay mutations, zero usernames/UserIds exported.

if type(_G.__BssTelemetryProbeStop) == "function" then
	pcall(_G.__BssTelemetryProbeStop)
end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StatsService = game:GetService("Stats")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
local getUpval = (debug and debug.getupvalue) or getupvalue
local tWait = (task and task.wait) or wait

local PROBE_SECONDS = tonumber(_G.BSSProbeSeconds) or 90
if PROBE_SECONDS < 10 then
	PROBE_SECONDS = 10
end
if PROBE_SECONDS > 600 then
	PROBE_SECONDS = 600
end

local SAMPLE_INTERVAL_SEC = 5
local EXPIRY_SWEEP_SEC = 2
local CORRELATE_WINDOW_SEC = 0.6
local MAX_RECENT_COLLECTS = 60
local MAX_EFFECT_NAMES = 40
local MAX_SAMPLES_PER_EFFECT = 2
local MAX_SAMPLES_PER_EVENT = 3
local MAX_SAMPLES_PER_PASSIVE = 2

local localName = LP and LP.Name or ""
local localDisplay = LP and LP.DisplayName or ""
local localUidStr = LP and tostring(LP.UserId) or ""
local initialJobId = tostring(game.JobId or "")

local stopped = false
local conns = {}
local zones = {}

local function trackConn(conn)
	if conn then
		conns[#conns + 1] = conn
	end
	return conn
end

local function disconnectAll()
	for i = 1, #conns do
		local c = conns[i]
		pcall(function()
			c:Disconnect()
		end)
	end
	conns = {}
end

local function scrubString(s)
	if type(s) ~= "string" then
		return s
	end
	local out = s
	if localName ~= "" and string.find(out, localName, 1, true) then
		out = string.gsub(out, localName, "<LOCAL_PLAYER>")
	end
	if localDisplay ~= "" and localDisplay ~= localName and string.find(out, localDisplay, 1, true) then
		out = string.gsub(out, localDisplay, "<LOCAL_DISPLAY>")
	end
	if localUidStr ~= "" and #localUidStr >= 5 and string.find(out, localUidStr, 1, true) then
		out = string.gsub(out, localUidStr, "<LOCAL_UID>")
	end
	return out
end

local function round2(v)
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	return math.floor(v * 100 + 0.5) / 100
end

local function sanitize(val, depth, seen, maxDepth)
	local t = (typeof and typeof(val)) or type(val)
	if t == "nil" or t == "boolean" then
		return val
	end
	if t == "string" then
		return scrubString(val)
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
		local okFull, full = pcall(function()
			return val:GetFullName()
		end)
		local name = okFull and tostring(full) or tostring(val.Name)
		return "[Instance:" .. tostring(val.ClassName) .. "] " .. scrubString(name)
	end
	if t == "Vector3" then
		return { _type = "Vector3", x = round2(val.X), y = round2(val.Y), z = round2(val.Z) }
	end
	if t == "Vector2" then
		return { _type = "Vector2", x = round2(val.X), y = round2(val.Y) }
	end
	if t == "Color3" then
		return { _type = "Color3", r = round2(val.R), g = round2(val.G), b = round2(val.B) }
	end
	if t == "CFrame" then
		local p = val.Position
		return { _type = "CFrame", x = round2(p.X), y = round2(p.Y), z = round2(p.Z) }
	end
	if t == "EnumItem" then
		return "[Enum] " .. tostring(val)
	end
	if t ~= "table" then
		return "[" .. tostring(t) .. "] " .. scrubString(tostring(val))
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
		if cap > 40 then
			cap = 40
		end
		for i = 1, cap do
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
		local cap = #keys
		if cap > 60 then
			cap = 60
		end
		for i = 1, cap do
			local k = keys[i]
			local v = val[k]
			if type(v) ~= "function" then
				out[scrubString(tostring(k))] = sanitize(v, depth + 1, seen, limit)
			end
		end
	end

	seen[val] = nil
	return out
end

local function safeFindChildPath(root, names)
	local node = root
	for i = 1, #names do
		if not node then
			return nil
		end
		local childName = names[i]
		node = node:FindFirstChild(childName)
	end
	return node
end

local function safeRequirePath(names)
	local inst = safeFindChildPath(RS, names)
	if not inst or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, inst)
	if ok then
		return mod
	end
	return nil
end

local function sortedKeys(tbl)
	local out = {}
	if type(tbl) == "table" then
		for k in pairs(tbl) do
			out[#out + 1] = tostring(k)
		end
		table.sort(out)
	end
	return out
end

local function loadZones()
	zones = {}
	local fz = workspace:FindFirstChild("FlowerZones")
	if not fz then
		return
	end
	local kids = fz:GetChildren()
	for i = 1, #kids do
		local z = kids[i]
		if z:IsA("BasePart") then
			local p = z.Position
			local h = z.Size * 0.5
			zones[#zones + 1] = {
				z.Name,
				p.X - h.X - 4,
				p.X + h.X + 4,
				p.Y - 12,
				p.Y + 45,
				p.Z - h.Z - 4,
				p.Z + h.Z + 4,
			}
		end
	end
end

local function findField(pos)
	if not pos then
		return nil
	end
	if #zones == 0 then
		loadZones()
	end
	local x = pos.X
	local y = pos.Y
	local z = pos.Z
	for i = 1, #zones do
		local q = zones[i]
		if x >= q[2] and x <= q[3] and y >= q[4] and y <= q[5] and z >= q[6] and z <= q[7] then
			return q[1]
		end
	end
	return nil
end

local function getPlayerPos()
	local ch = LP and LP.Character
	local rt = ch and ch:FindFirstChild("HumanoidRootPart")
	if rt and rt:IsA("BasePart") then
		return rt.Position
	end
	return nil
end

local function getHivePhase()
	local hv = LP and LP:FindFirstChild("Honeycomb")
	local hive = hv and hv.Value or nil
	if hive then
		local ph = hive:FindFirstChild("Phase")
		if ph then
			return tostring(ph.Value)
		end
	end
	return "Unknown"
end

local function countOtherPlayersInField(fieldName)
	if not fieldName then
		return 0
	end
	local n = 0
	local list = Players:GetPlayers()
	for i = 1, #list do
		local p = list[i]
		if p ~= LP then
			local ch = p.Character
			local rt = ch and ch:FindFirstChild("HumanoidRootPart")
			if rt and rt:IsA("BasePart") then
				if findField(rt.Position) == fieldName then
					n = n + 1
				end
			end
		end
	end
	return n
end

local function readCoreStats()
	local out = { honey = nil, pollen = nil, capacity = nil }
	local core = LP and LP:FindFirstChild("CoreStats")
	if not core then
		return out
	end
	local h = core:FindFirstChild("Honey")
	local p = core:FindFirstChild("Pollen")
	local c = core:FindFirstChild("Capacity")
	if h and h:IsA("ValueBase") then
		out.honey = tonumber(h.Value)
	end
	if p and p:IsA("ValueBase") then
		out.pollen = tonumber(p.Value)
	end
	if c and c:IsA("ValueBase") then
		out.capacity = tonumber(c.Value)
	end
	return out
end

local cscMod = safeRequirePath({ "ClientStatCache" })
local buffTileMod = safeRequirePath({ "Gui", "TileDisplay", "BuffTile" })

local function readClientStatCache()
	if not cscMod or type(cscMod.Get) ~= "function" then
		return nil
	end
	if type(getUpval) == "function" then
		local okU, a, b = pcall(getUpval, cscMod.Get, 1)
		if okU then
			if type(a) == "table" then
				return a
			elseif type(b) == "table" then
				return b
			end
		end
	end
	local okG, res = pcall(function()
		return cscMod:Get()
	end)
	if okG and type(res) == "table" then
		return res
	end
	return nil
end

local function cloneNumericMap(tbl)
	local out = {}
	if type(tbl) == "table" then
		for k, v in pairs(tbl) do
			local n = tonumber(v)
			if n and n == n then
				out[tostring(k)] = n
			end
		end
	end
	return out
end

local function diffNumericMaps(a, b)
	local out = {}
	if type(b) ~= "table" then
		return out
	end
	for k, vb in pairs(b) do
		local va = (type(a) == "table" and tonumber(a[k])) or 0
		local d = vb - va
		if d > 0 then
			out[k] = d
		end
	end
	return out
end

local function snapshotBalloon(st)
	if type(st) ~= "table" or type(st.HiveBalloon) ~= "table" then
		return nil
	end
	local hb = st.HiveBalloon
	return {
		Pollen = tonumber(hb.Pollen) or 0,
		PollenReached = tonumber(hb.PollenReached) or 0,
		LastDecayUpdate = tonumber(hb.LastDecayUpdate) or 0,
	}
end

local function snapshotEquipped(st)
	if type(st) ~= "table" then
		return {}
	end
	local acc = {}
	if type(st.EquippedAccessories) == "table" then
		for k, v in pairs(st.EquippedAccessories) do
			acc[tostring(k)] = tostring(v)
		end
	end
	return {
		collector = st.EquippedCollector and tostring(st.EquippedCollector) or nil,
		sprinkler = st.EquippedSprinkler and tostring(st.EquippedSprinkler) or nil,
		backpack = st.EquippedBackpack and tostring(st.EquippedBackpack) or nil,
		accessories = acc,
	}
end

local function snapshotStatsForDelta(st)
	local snap = {
		honey = 0,
		lifetimeHoney = 0,
		farmedHoney = 0,
		pollenAll = 0,
		pollenConverted = 0,
		pollenConvertedAtHive = 0,
		pollenColors = {},
		pollenZones = {},
		pollenByTag = {},
		collectibles = {},
		happenings = {},
		abilities = {},
		scalars = {},
		buffStacks = {},
		hiveBalloon = snapshotBalloon(st),
		equipped = snapshotEquipped(st),
	}
	if type(st) ~= "table" then
		return snap
	end
	snap.honey = tonumber(st.Honey) or 0
	local tot = type(st.Totals) == "table" and st.Totals or nil
	if tot then
		snap.lifetimeHoney = tonumber(tot.Honey) or 0
		snap.farmedHoney = tonumber(tot.FarmedHoney) or 0
		if type(tot.Pollen) == "table" then
			snap.pollenAll = tonumber(tot.Pollen.All) or 0
			snap.pollenConverted = tonumber(tot.Pollen.Converted) or 0
			snap.pollenConvertedAtHive = tonumber(tot.Pollen.ConvertedAtHive) or 0
			snap.pollenColors = cloneNumericMap(tot.Pollen.Colors)
			snap.pollenZones = cloneNumericMap(tot.Pollen.Zones)
			snap.pollenByTag = cloneNumericMap(tot.Pollen.ByTag)
		end
		snap.collectibles = cloneNumericMap(tot.Collectibles)
		snap.happenings = cloneNumericMap(tot.Happenings)

		local scalarKeys = {
			"BalloonsCreated",
			"Conversion Links",
			"StarsCaught",
			"CoconutsCaught",
			"CoconutsSpawned",
			"NumHoneyToggles",
			"FlowersPollinated",
			"HoneyFromPetals",
		}
		for i = 1, #scalarKeys do
			local sk = scalarKeys[i]
			snap.scalars[sk] = tonumber(tot[sk]) or 0
		end
		if type(tot.Blooms) == "table" and type(tot.Blooms.Defeated) == "table" then
			snap.scalars["Blooms.Defeated.Any"] = tonumber(tot.Blooms.Defeated.Any) or 0
		end

		for k, v in pairs(tot) do
			if type(k) == "string" and string.sub(k, -10) == "BuffStacks" then
				local n = tonumber(v)
				if n then
					snap.buffStacks[k] = n
				end
			end
		end
	end

	if type(st.Abilities) == "table" then
		for k, ab in pairs(st.Abilities) do
			if type(ab) == "table" then
				local tv = type(ab.TriggerValues) == "table" and tonumber(ab.TriggerValues[1]) or 0
				snap.abilities[tostring(k)] = {
					trigger = tv or 0,
					useTime = tonumber(ab.UseTime) or 0,
					onCooldown = ab.OnCooldown == true,
				}
			end
		end
	end

	return snap
end

local function computeStatDeltas(startSnap, endSnap)
	local abilityDeltas = {}
	for k, eAb in pairs(endSnap.abilities) do
		local sAb = startSnap.abilities[k]
		local sTrig = sAb and sAb.trigger or 0
		local sUse = sAb and sAb.useTime or 0
		abilityDeltas[k] = {
			triggerDelta = eAb.trigger - sTrig,
			useTimeChanged = eAb.useTime ~= sUse,
			startTrigger = sTrig,
			endTrigger = eAb.trigger,
		}
	end

	return {
		honey = {
			honeyDelta = endSnap.honey - startSnap.honey,
			lifetimeHoneyDelta = endSnap.lifetimeHoney - startSnap.lifetimeHoney,
			farmedHoneyDelta = endSnap.farmedHoney - startSnap.farmedHoney,
		},
		pollen = {
			allDelta = endSnap.pollenAll - startSnap.pollenAll,
			convertedDelta = endSnap.pollenConverted - startSnap.pollenConverted,
			convertedAtHiveDelta = endSnap.pollenConvertedAtHive - startSnap.pollenConvertedAtHive,
			colors = diffNumericMaps(startSnap.pollenColors, endSnap.pollenColors),
			zones = diffNumericMaps(startSnap.pollenZones, endSnap.pollenZones),
			byTag = diffNumericMaps(startSnap.pollenByTag, endSnap.pollenByTag),
		},
		collectibles = diffNumericMaps(startSnap.collectibles, endSnap.collectibles),
		happenings = diffNumericMaps(startSnap.happenings, endSnap.happenings),
		abilities = abilityDeltas,
		hiveBalloon = {
			start = startSnap.hiveBalloon,
			["end"] = endSnap.hiveBalloon,
		},
		scalars = diffNumericMaps(startSnap.scalars, endSnap.scalars),
		buffStacks = diffNumericMaps(startSnap.buffStacks, endSnap.buffStacks),
		equipped = {
			start = startSnap.equipped,
			["end"] = endSnap.equipped,
		},
	}
end

-- =========================================================================
-- Probe 1: Performance Accumulator (zero table allocations per RenderStepped)
-- =========================================================================
local frameCount = 0
local frameDtSum = 0
local frameMaxDt = 0
local frameDrops = 0
local frameFreezes = 0

local perfSamples = {}
local function getDataPingMs()
	local ping = nil
	pcall(function()
		local net = StatsService and StatsService:FindFirstChild("Network")
		local ssi = net and net:FindFirstChild("ServerStatsItem")
		local dp = ssi and ssi:FindFirstChild("Data Ping")
		if dp and type(dp.GetValue) == "function" then
			ping = tonumber(dp:GetValue())
		end
	end)
	if type(ping) ~= "number" or ping ~= ping or ping < 0 then
		return nil
	end
	return math.floor(ping + 0.5)
end

local function getNetPingMs()
	local ping = nil
	pcall(function()
		local np = LP:GetNetworkPing()
		if type(np) == "number" and np == np and np >= 0 then
			ping = np * 1000
		end
	end)
	if ping == nil then
		return nil
	end
	return math.floor(ping + 0.5)
end

local function getPhysFps()
	local fps = nil
	pcall(function()
		local v = workspace:GetRealPhysicsFPS()
		if type(v) == "number" and v == v and v >= 0 then
			fps = round2(v)
		end
	end)
	return fps
end

local function getUptimeSec()
	local up = nil
	pcall(function()
		local v = workspace.DistributedGameTime
		if type(v) == "number" and v == v and v >= 0 then
			up = math.floor(v)
		end
	end)
	return up
end

trackConn(RunService.RenderStepped:Connect(function(dt)
	frameCount = frameCount + 1
	frameDtSum = frameDtSum + dt
	if dt > frameMaxDt then
		frameMaxDt = dt
	end
	if dt > 0.05 then
		frameDrops = frameDrops + 1
	end
	if dt > 0.25 then
		frameFreezes = frameFreezes + 1
	end
end))

-- =========================================================================
-- Probe 2: CoreStats vs ClientStatCache Cadence & BuffTile Health
-- =========================================================================
local statCadenceSamples = {}
local lastCoreHoney = nil
local lastCscLifetimeHoney = nil
local coreHoneyChanges = 0
local cscLifetimeHoneyChanges = 0
local cscUpdateTimestamps = {}

local buffTileOk = 0
local buffTileFail = 0
local buffTileSample = nil

local function sampleBuffTile()
	if not buffTileMod or type(buffTileMod.GetBuffTile) ~= "function" or type(getUpval) ~= "function" then
		buffTileFail = buffTileFail + 1
		return
	end
	local ok1, g1 = pcall(getUpval, buffTileMod.GetBuffTile, 1)
	local ok2, g2 = pcall(getUpval, buffTileMod.GetBuffTile, 2)
	local t1 = (ok1 and type(g1) == "table" and g1.TilesByTag) or nil
	local t2 = (ok2 and type(g2) == "table" and g2.TilesByTag) or nil
	if not t1 and not t2 then
		buffTileFail = buffTileFail + 1
		return
	end
	buffTileOk = buffTileOk + 1
	if not buffTileSample then
		local dump = { group1 = {}, group2 = {} }
		if t1 then
			for tag, tl in pairs(t1) do
				if type(tl) == "table" then
					dump.group1[tostring(tag)] = {
						Combo = tonumber(tl.Combo),
						TimerDur = tonumber(tl.TimerDur),
						hasTimerStart = type(tl.TimerStart) == "number",
					}
				end
			end
		end
		if t2 then
			for tag, tl in pairs(t2) do
				if type(tl) == "table" then
					dump.group2[tostring(tag)] = {
						Combo = tonumber(tl.Combo),
						TimerDur = tonumber(tl.TimerDur),
						hasTimerStart = type(tl.TimerStart) == "number",
					}
				end
			end
		end
		buffTileSample = dump
	end
end

-- =========================================================================
-- Probe 3: World Balloons Inspector
-- =========================================================================
local function inspectSingleBalloon(inst)
	local entry = {
		className = inst.ClassName,
		children = {},
		values = {},
		texts = {},
	}
	local kids = inst:GetDescendants()
	local cap = #kids
	if cap > 60 then
		cap = 60
	end
	local topKids = inst:GetChildren()
	for i = 1, #topKids do
		local c = topKids[i]
		entry.children[#entry.children + 1] = c.Name .. ":" .. c.ClassName
	end
	for i = 1, cap do
		local d = kids[i]
		if d:IsA("ValueBase") and d.Name ~= "PlayerName" then
			local okV, v = pcall(function()
				return d.Value
			end)
			if okV then
				entry.values[d.Name] = sanitize(v, 0, {}, 2)
			end
		elseif d:IsA("TextLabel") or d:IsA("TextButton") then
			local okT, tx = pcall(function()
				return d.Text
			end)
			if okT and type(tx) == "string" and tx ~= "" then
				entry.texts[#entry.texts + 1] = scrubString(tx)
			end
		end
	end
	return entry
end

local function inspectBalloonFolder(folderName)
	local out = { exists = false, total = 0, localCount = 0, otherCount = 0, localSamples = {} }
	local balloonsRoot = workspace:FindFirstChild("Balloons")
	local folder = balloonsRoot and balloonsRoot:FindFirstChild(folderName)
	if not folder then
		return out
	end
	out.exists = true
	local kids = folder:GetChildren()
	out.total = #kids
	for i = 1, #kids do
		local b = kids[i]
		local pn = b:FindFirstChild("PlayerName")
		local isLocal = false
		if pn and pn:IsA("ValueBase") then
			local okV, v = pcall(function()
				return pn.Value
			end)
			if okV and tostring(v) == localName then
				isLocal = true
			end
		end
		if isLocal then
			out.localCount = out.localCount + 1
			if #out.localSamples < 3 then
				out.localSamples[#out.localSamples + 1] = inspectSingleBalloon(b)
			end
		else
			out.otherCount = out.otherCount + 1
		end
	end
	return out
end

local function inspectBalloons(stageLabel, elapsedSec)
	return {
		stage = stageLabel,
		elapsedSec = round2(elapsedSec),
		fieldBalloons = inspectBalloonFolder("FieldBalloons"),
		hiveBalloons = inspectBalloonFolder("HiveBalloons"),
	}
end

-- =========================================================================
-- Probe 4: Passive ReplicatedStorage.Events .OnClientEvent Listeners
-- =========================================================================
local eventsRoot = RS:FindFirstChild("Events")
local probeStartClock = os.clock()
local probeStartEpoch = os.time()

loadZones()
local initStats = readClientStatCache()
local startSnap = snapshotStatsForDelta(initStats)

local lastCollectiblesSnapshot = cloneNumericMap(initStats and initStats.Totals and initStats.Totals.Collectibles or nil)

local AGGREGATE_COLLECTIBLE_KEYS = {
	All = true,
	Ability = true,
	["Bee Ability"] = true,
	Blue = true,
	Red = true,
	White = true,
	["Blue Ability"] = true,
	["Red Ability"] = true,
	["White Ability"] = true,
	["Blue Bee Ability"] = true,
	["Red Bee Ability"] = true,
	["White Bee Ability"] = true,
	["Colorless Bee Ability"] = true,
	["Mythic Bee Ability"] = true,
	["Legendary Bee Ability"] = true,
	["Epic Bee Ability"] = true,
	["Rare Bee Ability"] = true,
	["Common Bee Ability"] = true,
	["Event Bee Ability"] = true,
	Battle = true,
	Boost = true,
	Bomb = true,
	Mark = true,
}

local function isAggregateKey(k)
	if AGGREGATE_COLLECTIBLE_KEYS[k] then
		return true
	end
	if type(k) == "string" and string.sub(k, 1, 3) == "In " then
		return true
	end
	return false
end

local collectibleProbe = {
	attached = false,
	spawnCount = 0,
	collectCount = 0,
	destroyCount = 0,
	timerExpiredCount = 0,
	unmatchedCollectCount = 0,
	unmatchedDestroyCount = 0,
	otherActions = {},
	icons = {},
	iconCorrelations = {},
	aggregateCorrelations = {},
	sampleSpawn = nil,
	sampleCollect = nil,
}

local activeTokens = {}
local recentCollects = {}

local function ensureIconEntry(iconKey)
	local e = collectibleProbe.icons[iconKey]
	if not e then
		e = {
			spawns = 0,
			collects = 0,
			destroys = 0,
			expired = 0,
			rainbowCount = 0,
			otherPlayersPresentSpawns = 0,
			fields = {},
			minDistSpawn = nil,
			maxDistSpawn = nil,
			minDistCollect = nil,
			maxDistCollect = nil,
			sampleKeys = nil,
		}
		collectibleProbe.icons[iconKey] = e
	end
	return e
end

local function updateMinMax(tbl, minKey, maxKey, val)
	if type(val) ~= "number" or val ~= val then
		return
	end
	local r = round2(val)
	if tbl[minKey] == nil or r < tbl[minKey] then
		tbl[minKey] = r
	end
	if tbl[maxKey] == nil or r > tbl[maxKey] then
		tbl[maxKey] = r
	end
end

local function connectRemote(name, fn)
	if not eventsRoot then
		return false
	end
	local ev = eventsRoot:FindFirstChild(name)
	if not ev or not ev:IsA("RemoteEvent") then
		return false
	end
	local ok, conn = pcall(function()
		return ev.OnClientEvent:Connect(fn)
	end)
	if ok and conn then
		trackConn(conn)
		return true
	end
	return false
end

collectibleProbe.attached = connectRemote("CollectibleEvent", function(action, data)
	local okErr, _ = pcall(function()
		if action == "Spawn" and type(data) == "table" then
			collectibleProbe.spawnCount = collectibleProbe.spawnCount + 1
			local id = data.ID
			local iconKey = tostring(data.Icon or "UNKNOWN")
			local pos = (typeof and typeof(data.Pos) == "Vector3") and data.Pos or nil
			local field = findField(pos) or "None"
			local pPos = getPlayerPos()
			local dist = (pos and pPos) and (pos - pPos).Magnitude or nil
			local others = countOtherPlayersInField(field ~= "None" and field or nil)

			local iconEntry = ensureIconEntry(iconKey)
			iconEntry.spawns = iconEntry.spawns + 1
			iconEntry.fields[field] = (iconEntry.fields[field] or 0) + 1
			if data.Rainbow == true then
				iconEntry.rainbowCount = iconEntry.rainbowCount + 1
			end
			if others > 0 then
				iconEntry.otherPlayersPresentSpawns = iconEntry.otherPlayersPresentSpawns + 1
			end
			if dist then
				updateMinMax(iconEntry, "minDistSpawn", "maxDistSpawn", dist)
			end
			if not iconEntry.sampleKeys then
				iconEntry.sampleKeys = sortedKeys(data)
			end
			if not collectibleProbe.sampleSpawn then
				collectibleProbe.sampleSpawn = sanitize(data, 0, {}, 3)
			end

			if id ~= nil then
				activeTokens[id] = {
					icon = iconKey,
					field = field,
					dur = tonumber(data.Dur) or 15,
					spawnTime = tonumber(data.SpawnTime),
					spawnClock = os.clock(),
					rainbow = data.Rainbow == true,
					transparent = data.Transparent == true,
					treasureId = data.TreasureID,
					distToPlayer = dist,
					otherPlayersInField = others,
				}
			end
		elseif action == "Collect" and type(data) == "table" then
			collectibleProbe.collectCount = collectibleProbe.collectCount + 1
			if not collectibleProbe.sampleCollect then
				collectibleProbe.sampleCollect = sanitize(data, 0, {}, 3)
			end
			local id = data.ID
			local tok = (id ~= nil) and activeTokens[id] or nil
			if tok then
				activeTokens[id] = nil
				local iconEntry = ensureIconEntry(tok.icon)
				iconEntry.collects = iconEntry.collects + 1
				local pPos = getPlayerPos()
				local collectDist = tok.distToPlayer
				if pPos and tok.field and tok.field ~= "None" then
					-- Reuse spawn distance when collect payload omits Pos
					collectDist = tok.distToPlayer
				end
				if collectDist then
					updateMinMax(iconEntry, "minDistCollect", "maxDistCollect", collectDist)
				end
				recentCollects[#recentCollects + 1] = {
					clock = os.clock(),
					icon = tok.icon,
					field = tok.field,
				}
				if #recentCollects > MAX_RECENT_COLLECTS then
					table.remove(recentCollects, 1)
				end
			else
				collectibleProbe.unmatchedCollectCount = collectibleProbe.unmatchedCollectCount + 1
			end
		elseif action == "Destroy" then
			collectibleProbe.destroyCount = collectibleProbe.destroyCount + 1
			local id = data
			local tok = (id ~= nil) and activeTokens[id] or nil
			if tok then
				activeTokens[id] = nil
				local iconEntry = ensureIconEntry(tok.icon)
				iconEntry.destroys = iconEntry.destroys + 1
			else
				collectibleProbe.unmatchedDestroyCount = collectibleProbe.unmatchedDestroyCount + 1
			end
		else
			local ak = tostring(action)
			collectibleProbe.otherActions[ak] = (collectibleProbe.otherActions[ak] or 0) + 1
		end
	end)
	return okErr
end)

local function sweepExpiredTokens()
	local serverTickObj = workspace:FindFirstChild("ServerTick")
	local serverTick = (serverTickObj and serverTickObj:IsA("ValueBase")) and tonumber(serverTickObj.Value) or nil
	local nowClk = os.clock()
	local toRemove = {}
	for id, tok in pairs(activeTokens) do
		local expired = false
		if serverTick and tok.spawnTime and tok.dur then
			if (serverTick - tok.spawnTime) >= tok.dur then
				expired = true
			end
		elseif (nowClk - tok.spawnClock) >= ((tok.dur or 15) + 1) then
			expired = true
		end
		if expired then
			toRemove[#toRemove + 1] = id
		end
	end
	for i = 1, #toRemove do
		local id = toRemove[i]
		local tok = activeTokens[id]
		if tok then
			activeTokens[id] = nil
			collectibleProbe.timerExpiredCount = collectibleProbe.timerExpiredCount + 1
			local iconEntry = ensureIconEntry(tok.icon)
			iconEntry.expired = iconEntry.expired + 1
		end
	end
end

local satProbe = {
	attached = false,
	eventCount = 0,
	totalIncrements = {},
	samplePayloadKeys = nil,
}

satProbe.attached = connectRemote("ServerAbilityTokenEvent", function(deltaMap)
	pcall(function()
		satProbe.eventCount = satProbe.eventCount + 1
		if type(deltaMap) ~= "table" then
			return
		end
		if not satProbe.samplePayloadKeys then
			satProbe.samplePayloadKeys = sortedKeys(deltaMap)
		end
		local nowClk = os.clock()
		local incKeys = {}
		for k, v in pairs(deltaMap) do
			local ks = tostring(k)
			local nv = tonumber(v)
			if nv then
				local prev = lastCollectiblesSnapshot[ks] or 0
				local diff = nv - prev
				if diff > 0 then
					satProbe.totalIncrements[ks] = (satProbe.totalIncrements[ks] or 0) + diff
					incKeys[#incKeys + 1] = ks
				end
				lastCollectiblesSnapshot[ks] = nv
			end
		end

		if #incKeys > 0 and #recentCollects > 0 then
			local matchedIcons = {}
			for i = #recentCollects, 1, -1 do
				local rc = recentCollects[i]
				if (nowClk - rc.clock) <= CORRELATE_WINDOW_SEC then
					matchedIcons[rc.icon] = true
				else
					break
				end
			end
			for iconKey in pairs(matchedIcons) do
				for i = 1, #incKeys do
					local tk = incKeys[i]
					local bucket = isAggregateKey(tk) and collectibleProbe.aggregateCorrelations or collectibleProbe.iconCorrelations
					bucket[iconKey] = bucket[iconKey] or {}
					bucket[iconKey][tk] = (bucket[iconKey][tk] or 0) + 1
				end
			end
		end
	end)
end)

local passiveProbe = {
	attached = false,
	eventCount = 0,
	byPassive = {},
	samples = {},
}

passiveProbe.attached = connectRemote("PlayerAbilityEvent", function(payload)
	pcall(function()
		passiveProbe.eventCount = passiveProbe.eventCount + 1
		if type(payload) ~= "table" then
			return
		end
		for passiveName, info in pairs(payload) do
			local pn = tostring(passiveName)
			local act = (type(info) == "table" and info.Action) and tostring(info.Action) or "UNKNOWN"
			passiveProbe.byPassive[pn] = passiveProbe.byPassive[pn] or {}
			passiveProbe.byPassive[pn][act] = (passiveProbe.byPassive[pn][act] or 0) + 1
			passiveProbe.samples[pn] = passiveProbe.samples[pn] or {}
			if #passiveProbe.samples[pn] < MAX_SAMPLES_PER_PASSIVE then
				passiveProbe.samples[pn][#passiveProbe.samples[pn] + 1] = sanitize(info, 0, {}, 4)
			end
		end
	end)
end)

local localFxProbe = {
	attached = false,
	eventCount = 0,
	distinctEffects = 0,
	byEffect = {},
	samples = {},
}

localFxProbe.attached = connectRemote("LocalFX", function(fxName, payload)
	pcall(function()
		localFxProbe.eventCount = localFxProbe.eventCount + 1
		local en = tostring(fxName)
		local entry = localFxProbe.byEffect[en]
		if not entry then
			if localFxProbe.distinctEffects >= MAX_EFFECT_NAMES then
				return
			end
			localFxProbe.distinctEffects = localFxProbe.distinctEffects + 1
			entry = {
				total = 0,
				localPlayerCount = 0,
				otherPlayerCount = 0,
				unknownOwnerCount = 0,
			}
			localFxProbe.byEffect[en] = entry
		end
		entry.total = entry.total + 1
		if type(payload) == "table" and payload.Char ~= nil then
			if payload.Char == LP.Character then
				entry.localPlayerCount = entry.localPlayerCount + 1
			else
				entry.otherPlayerCount = entry.otherPlayerCount + 1
			end
		else
			entry.unknownOwnerCount = entry.unknownOwnerCount + 1
		end

		localFxProbe.samples[en] = localFxProbe.samples[en] or {}
		if #localFxProbe.samples[en] < MAX_SAMPLES_PER_EFFECT then
			localFxProbe.samples[en][#localFxProbe.samples[en] + 1] = sanitize(payload, 0, {}, 3)
		end
	end)
end)

local buffEventProbe = {
	attached = false,
	eventCount = 0,
	byAction = {},
	samples = {},
}

buffEventProbe.attached = connectRemote("ServerBuffEvent", function(a, b, c, d, e, f)
	pcall(function()
		buffEventProbe.eventCount = buffEventProbe.eventCount + 1
		local ak = tostring(a)
		buffEventProbe.byAction[ak] = (buffEventProbe.byAction[ak] or 0) + 1
		if #buffEventProbe.samples < MAX_SAMPLES_PER_EVENT then
			buffEventProbe.samples[#buffEventProbe.samples + 1] = sanitize({ a, b, c, d, e, f }, 0, {}, 3)
		end
	end)
end)

local miscEvents = {}
local function makeMiscListener(evName)
	local rec = { attached = false, eventCount = 0, samples = {} }
	miscEvents[evName] = rec
	rec.attached = connectRemote(evName, function(...)
		local args = { ... }
		pcall(function()
			rec.eventCount = rec.eventCount + 1
			if #rec.samples < MAX_SAMPLES_PER_EVENT then
				rec.samples[#rec.samples + 1] = sanitize(args, 0, {}, 3)
			end
		end)
	end)
end

makeMiscListener("BalloonInflate")
makeMiscListener("InstantConvertEvent")
makeMiscListener("BeeConversionLink")
makeMiscListener("BeePopup")
makeMiscListener("ReceiveAlert")

-- =========================================================================
-- Run Probe Loop
-- =========================================================================
local balloonSnapshots = {}
balloonSnapshots[#balloonSnapshots + 1] = inspectBalloons("start", 0)
local capturedMidBalloons = false

local function recordPeriodicSample(elapsedSec)
	-- Performance sample
	local renderFps = nil
	if frameDtSum > 0 then
		renderFps = round2(frameCount / frameDtSum)
	end
	local maxFrameMs = round2(frameMaxDt * 1000)
	local curFrames = frameCount
	local curDrops = frameDrops
	local curFreezes = frameFreezes
	frameCount = 0
	frameDtSum = 0
	frameMaxDt = 0
	frameDrops = 0
	frameFreezes = 0

	perfSamples[#perfSamples + 1] = {
		elapsedSec = round2(elapsedSec),
		dataPingMs = getDataPingMs(),
		netPingMs = getNetPingMs(),
		physFps = getPhysFps(),
		renderFps = renderFps,
		frames = curFrames,
		maxFrameMs = maxFrameMs,
		drops = curDrops,
		freezes = curFreezes,
		uptimeSec = getUptimeSec(),
		playerCount = #Players:GetPlayers(),
		jobIdChanged = tostring(game.JobId or "") ~= initialJobId,
	}

	-- CoreStats vs ClientStatCache cadence sample
	local cs = readCoreStats()
	local st = readClientStatCache()
	local cscH = st and tonumber(st.Honey) or nil
	local cscLh = st and st.Totals and tonumber(st.Totals.Honey) or nil
	local cscP = st and tonumber(st.Pollen) or nil
	local pos = getPlayerPos()
	local curField = findField(pos)
	local othersInField = countOtherPlayersInField(curField)

	if cs.honey ~= nil then
		if lastCoreHoney ~= nil and cs.honey ~= lastCoreHoney then
			coreHoneyChanges = coreHoneyChanges + 1
		end
		lastCoreHoney = cs.honey
	end
	if cscLh ~= nil then
		if lastCscLifetimeHoney ~= nil and cscLh ~= lastCscLifetimeHoney then
			cscLifetimeHoneyChanges = cscLifetimeHoneyChanges + 1
			cscUpdateTimestamps[#cscUpdateTimestamps + 1] = round2(elapsedSec)
		end
		lastCscLifetimeHoney = cscLh
	end

	statCadenceSamples[#statCadenceSamples + 1] = {
		elapsedSec = round2(elapsedSec),
		coreHoney = cs.honey,
		corePollen = cs.pollen,
		coreCapacity = cs.capacity,
		cscHoney = cscH,
		cscLifetimeHoney = cscLh,
		cscPollen = cscP,
		hiveBalloon = snapshotBalloon(st),
		hivePhase = getHivePhase(),
		currentField = curField,
		otherPlayersInSameField = othersInField,
	}

	sampleBuffTile()
end

local function finishProbe(early)
	if stopped then
		return
	end
	stopped = true
	disconnectAll()
	_G.__BssTelemetryProbeStop = nil

	sweepExpiredTokens()

	local elapsedSec = os.clock() - probeStartClock
	balloonSnapshots[#balloonSnapshots + 1] = inspectBalloons("end", elapsedSec)

	local endStats = readClientStatCache()
	local endSnap = snapshotStatsForDelta(endStats)
	local statDeltas = computeStatDeltas(startSnap, endSnap)

	local avgSecBetweenCsc = nil
	if #cscUpdateTimestamps >= 2 then
		local sumDiff = 0
		for i = 2, #cscUpdateTimestamps do
			sumDiff = sumDiff + (cscUpdateTimestamps[i] - cscUpdateTimestamps[i - 1])
		end
		avgSecBetweenCsc = round2(sumDiff / (#cscUpdateTimestamps - 1))
	end

	local remainingActive = 0
	for _ in pairs(activeTokens) do
		remainingActive = remainingActive + 1
	end

	local avgRenderFps = nil
	local avgDataPing = nil
	local fpsSum = 0
	local fpsCnt = 0
	local pingSum = 0
	local pingCnt = 0
	for i = 1, #perfSamples do
		local s = perfSamples[i]
		if type(s.renderFps) == "number" then
			fpsSum = fpsSum + s.renderFps
			fpsCnt = fpsCnt + 1
		end
		if type(s.dataPingMs) == "number" then
			pingSum = pingSum + s.dataPingMs
			pingCnt = pingCnt + 1
		end
	end
	if fpsCnt > 0 then
		avgRenderFps = round2(fpsSum / fpsCnt)
	end
	if pingCnt > 0 then
		avgDataPing = round2(pingSum / pingCnt)
	end

	local report = {
		probeVersion = "1.0",
		stoppedEarly = early == true,
		capturedAt = os.time(),
		capturedAtUtc = os.date("!%Y-%m-%dT%H:%M:%SZ"),
		startedAt = probeStartEpoch,
		requestedDurationSec = PROBE_SECONDS,
		actualDurationSec = round2(elapsedSec),
		otherPlayersCount = math.max(0, #Players:GetPlayers() - 1),
		jobIdChanged = tostring(game.JobId or "") ~= initialJobId,
		perf = {
			avgRenderFps = avgRenderFps,
			avgDataPingMs = avgDataPing,
			samples = perfSamples,
		},
		statCadence = {
			coreHoneyChanges = coreHoneyChanges,
			cscLifetimeHoneyChanges = cscLifetimeHoneyChanges,
			avgSecBetweenCscUpdates = avgSecBetweenCsc,
			cscUpdateTimestamps = cscUpdateTimestamps,
			samples = statCadenceSamples,
		},
		buffTileProbe = {
			okReads = buffTileOk,
			failReads = buffTileFail,
			activeTilesSample = buffTileSample,
		},
		worldBalloons = balloonSnapshots,
		events = {
			CollectibleEvent = {
				attached = collectibleProbe.attached,
				spawnCount = collectibleProbe.spawnCount,
				collectCount = collectibleProbe.collectCount,
				destroyCount = collectibleProbe.destroyCount,
				timerExpiredCount = collectibleProbe.timerExpiredCount,
				remainingActiveAtEnd = remainingActive,
				unmatchedCollectCount = collectibleProbe.unmatchedCollectCount,
				unmatchedDestroyCount = collectibleProbe.unmatchedDestroyCount,
				otherActions = collectibleProbe.otherActions,
				icons = collectibleProbe.icons,
				iconCorrelations = collectibleProbe.iconCorrelations,
				aggregateCorrelations = collectibleProbe.aggregateCorrelations,
				sampleSpawn = collectibleProbe.sampleSpawn,
				sampleCollect = collectibleProbe.sampleCollect,
			},
			ServerAbilityTokenEvent = satProbe,
			PlayerAbilityEvent = passiveProbe,
			LocalFX = localFxProbe,
			ServerBuffEvent = buffEventProbe,
			BalloonInflate = miscEvents.BalloonInflate,
			InstantConvertEvent = miscEvents.InstantConvertEvent,
			BeeConversionLink = miscEvents.BeeConversionLink,
			BeePopup = miscEvents.BeePopup,
			ReceiveAlert = miscEvents.ReceiveAlert,
		},
		statDeltas = statDeltas,
	}

	local bytes = 0
	if type(writefile) == "function" then
		local okEnc, json = pcall(function()
			return HttpService:JSONEncode(report)
		end)
		if okEnc and type(json) == "string" then
			local okW, errW = pcall(writefile, "bss_telemetry_probe.json", json)
			if okW then
				bytes = #json
			else
				warn("[BSS Probe] writefile failed: " .. tostring(errW))
			end
		else
			warn("[BSS Probe] JSONEncode failed: " .. tostring(json))
		end
	else
		warn("[BSS Probe] Executor lacks writefile(); cannot write bss_telemetry_probe.json")
	end

	print(string.format(
		"[BSS Probe] Done (%ds, %d bytes) | Tokens S:%d C:%d E:%d D:%d | Pollen.All +%s | RenderFPS:%s | DataPing:%sms",
		math.floor(elapsedSec + 0.5),
		bytes,
		collectibleProbe.spawnCount,
		collectibleProbe.collectCount,
		collectibleProbe.timerExpiredCount,
		collectibleProbe.destroyCount,
		tostring(statDeltas.pollen.allDelta),
		tostring(avgRenderFps or "N/A"),
		tostring(avgDataPing or "N/A")
	))
end

_G.__BssTelemetryProbeStop = function()
	finishProbe(true)
end

print(string.format(
	"[BSS Probe] Started (%ds passive read-only capture, %d flower zones). Keep farming normally!",
	PROBE_SECONDS,
	#zones
))

recordPeriodicSample(0)

local nextSampleAt = probeStartClock + SAMPLE_INTERVAL_SEC
local nextSweepAt = probeStartClock + EXPIRY_SWEEP_SEC
local midpointSec = math.floor(PROBE_SECONDS / 2)

while not stopped do
	tWait(0.5)
	if stopped then
		break
	end
	local nowClk = os.clock()
	local el = nowClk - probeStartClock
	if nowClk >= nextSweepAt then
		nextSweepAt = nowClk + EXPIRY_SWEEP_SEC
		sweepExpiredTokens()
	end
	if not capturedMidBalloons and el >= midpointSec then
		capturedMidBalloons = true
		balloonSnapshots[#balloonSnapshots + 1] = inspectBalloons("midpoint", el)
	end
	if nowClk >= nextSampleAt then
		nextSampleAt = nowClk + SAMPLE_INTERVAL_SEC
		recordPeriodicSample(el)
	end
	if el >= PROBE_SECONDS then
		break
	end
end

finishProbe(false)
