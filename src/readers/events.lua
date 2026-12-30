-- readers/events.lua — Passive read-only .OnClientEvent telemetry for verified non-shared events.
local G = _G.BlueHiveSync
local RS = G.Services.RS
local LP = G.Account.LP
local ST = G.State
local D = G.Data

local E = {}

local attached = false
local activeTokens = {}
local tokenStats = {}
local passiveUses = {}
local popStarPeaks = {}
local curPopBubbles = 0
local popStarGrowEvents = 0
local localBubbleBloatCollects = 0

local function ensureTokenStat(name)
	local e = tokenStats[name]
	if not e then
		e = { s = 0, c = 0, e = 0, d = 0 }
		tokenStats[name] = e
	end
	return e
end

local function flushPopStarPeak()
	if curPopBubbles > 0 then
		if #popStarPeaks < 40 then
			popStarPeaks[#popStarPeaks + 1] = curPopBubbles
		end
		curPopBubbles = 0
	end
end

local function connectRemote(eventsRoot, evName, fn)
	local ev = eventsRoot:FindFirstChild(evName)
	if not ev or not ev:IsA("RemoteEvent") then
		return false
	end
	local ok, conn = pcall(function()
		return ev.OnClientEvent:Connect(fn)
	end)
	if ok and conn then
		ST.conns[#ST.conns + 1] = conn
		return true
	end
	return false
end

function E.init()
	if attached then
		return
	end
	local eventsRoot = RS:FindFirstChild("Events")
	if not eventsRoot then
		return
	end
	attached = true

	-- CollectibleEvent: track whitelisted non-shared bee ability tokens only
	connectRemote(eventsRoot, "CollectibleEvent", function(action, data)
		pcall(function()
			if action == "Spawn" and type(data) == "table" then
				local icon = tostring(data.Icon or "")
				local assetId = string.match(icon, "%d+")
				local tokenName = assetId and D.tokenIcons and D.tokenIcons[assetId] or nil
				if not tokenName then
					return
				end
				local entry = ensureTokenStat(tokenName)
				entry.s = entry.s + 1
				if data.ID ~= nil then
					activeTokens[data.ID] = {
						name = tokenName,
						dur = tonumber(data.Dur) or 15,
						spawnTime = tonumber(data.SpawnTime),
						spawnClock = os.clock(),
					}
				end
			elseif action == "Collect" and type(data) == "table" then
				local id = data.ID
				local tok = (id ~= nil) and activeTokens[id] or nil
				if tok then
					activeTokens[id] = nil
					local entry = ensureTokenStat(tok.name)
					entry.c = entry.c + 1
				end
			elseif action == "Destroy" then
				local id = data
				local tok = (id ~= nil) and activeTokens[id] or nil
				if tok then
					activeTokens[id] = nil
					local entry = ensureTokenStat(tok.name)
					entry.d = entry.d + 1
				end
			end
		end)
	end)

	-- PlayerAbilityEvent: passive activations (Action == "Use")
	connectRemote(eventsRoot, "PlayerAbilityEvent", function(payload)
		pcall(function()
			if type(payload) ~= "table" then
				return
			end
			for passiveName, info in pairs(payload) do
				if type(info) == "table" and info.Action == "Use" then
					local k = tostring(passiveName)
					passiveUses[k] = (passiveUses[k] or 0) + 1
				end
			end
		end)
	end)

	-- LocalFX: strict local-player ownership check (payload.Char == LP.Character)
	connectRemote(eventsRoot, "LocalFX", function(fxName, payload)
		pcall(function()
			if type(payload) ~= "table" or payload.Char ~= LP.Character then
				return
			end
			if fxName == "PopStar" then
				local b = tonumber(payload.Bubbles) or 0
				if payload.Action == "Pop" or payload.Action == "End" then
					if b > curPopBubbles then
						curPopBubbles = b
					end
					flushPopStarPeak()
				elseif b > 0 then
					popStarGrowEvents = popStarGrowEvents + 1
					if b < curPopBubbles then
						flushPopStarPeak()
					end
					if b > curPopBubbles then
						curPopBubbles = b
					end
				end
			elseif fxName == "BubbleBloatCollect" then
				localBubbleBloatCollects = localBubbleBloatCollects + 1
			end
		end)
	end)
end

function E.sweepExpired()
	local serverTickObj = workspace:FindFirstChild("ServerTick")
	local serverTick = (serverTickObj and serverTickObj:IsA("ValueBase")) and tonumber(serverTickObj.Value) or nil
	local nowClk = os.clock()
	local expiredIds = {}
	for id, tok in pairs(activeTokens) do
		local isExp = false
		if serverTick and tok.spawnTime and tok.dur then
			if (serverTick - tok.spawnTime) >= tok.dur then
				isExp = true
			end
		elseif (nowClk - tok.spawnClock) >= ((tok.dur or 15) + 1) then
			isExp = true
		end
		if isExp then
			expiredIds[#expiredIds + 1] = id
		end
	end
	for i = 1, #expiredIds do
		local id = expiredIds[i]
		local tok = activeTokens[id]
		if tok then
			activeTokens[id] = nil
			local entry = ensureTokenStat(tok.name)
			entry.e = entry.e + 1
		end
	end
end

function E.snapshot()
	E.sweepExpired()
	local effCopy = {}
	for name, st in pairs(tokenStats) do
		effCopy[name] = { s = st.s, c = st.c, e = st.e, d = st.d }
	end
	local usesCopy = {}
	for name, n in pairs(passiveUses) do
		usesCopy[name] = n
	end
	local peaksCopy = {}
	for i = 1, #popStarPeaks do
		peaksCopy[i] = popStarPeaks[i]
	end
	return {
		tokenEfficiency = effCopy,
		passiveUses = usesCopy,
		popStar = {
			peaks = G.Util.arr(peaksCopy),
			activePeak = curPopBubbles,
			growEvents = popStarGrowEvents,
			bloatCollects = localBubbleBloatCollects,
		},
	}
end

function E.reset()
	tokenStats = {}
	passiveUses = {}
	popStarPeaks = {}
	curPopBubbles = 0
	popStarGrowEvents = 0
	localBubbleBloatCollects = 0
end

G.Readers = G.Readers or {}
G.Readers.Events = E
return E
