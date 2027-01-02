-- monitor/lag.lua — Server lag detector (3x Discord pings) and kick-all VIP server reset.
local G = _G.BlueHiveSync
local Players = G.Services.Players
local LP = G.Account.LP
local Env = G.Env

local Lag = {
	LastPing = 0,
	LastFps = 0,
	LastUptime = 0,
	IsLagging = false,
	SustainedSec = 0,
	IsResetting = false,
}

local lagStartAt = nil
local lastAlertAt = 0
local lastUptimeResetAt = 0
local alertInFlight = false

local function mcfg()
	return G.Config.monitor
end

local function log(actionType, msg)
	if G.Monitor and G.Monitor.Logger then
		G.Monitor.Logger.Log(actionType, msg)
	end
end

local function notifyUI()
	if G.UI and type(G.UI.UpdateMonitor) == "function" then
		pcall(G.UI.UpdateMonitor)
	end
end

function Lag.GetPingMs()
	local ping = nil
	pcall(function()
		local stats = game:GetService("Stats")
		local net = stats and stats:FindFirstChild("Network")
		local ssi = net and net:FindFirstChild("ServerStatsItem")
		local dp = ssi and ssi:FindFirstChild("Data Ping")
		if dp and type(dp.GetValue) == "function" then
			ping = tonumber(dp:GetValue())
		end
	end)
	if ping == nil then
		pcall(function()
			local np = LP:GetNetworkPing()
			if type(np) == "number" then
				ping = np * 1000
			end
		end)
	end
	if type(ping) ~= "number" or ping ~= ping or ping < 0 then
		return 0
	end
	return math.floor(ping + 0.5)
end

function Lag.GetPhysicsFps()
	local fps = 0
	pcall(function()
		local v = workspace:GetRealPhysicsFPS()
		if type(v) == "number" and v == v and v >= 0 then
			fps = math.floor(v + 0.5)
		end
	end)
	return fps
end

function Lag.GetUptimeSeconds()
	local sec = 0
	pcall(function()
		local v = workspace.DistributedGameTime
		if type(v) == "number" and v == v and v >= 0 then
			sec = math.floor(v)
		end
	end)
	return sec
end

function Lag.FormatUptime(sec)
	sec = math.max(0, math.floor(tonumber(sec) or 0))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	if h > 0 then
		return string.format("%dh %dm", h, m)
	elseif m > 0 then
		return string.format("%dm %ds", m, s)
	end
	return string.format("%ds", s)
end

function Lag.GetSnapshot()
	local up = Lag.GetUptimeSeconds()
	Lag.LastUptime = up
	return {
		pingMs = Lag.LastPing,
		physFps = Lag.LastFps,
		uptimeSec = up,
		uptimeStr = Lag.FormatUptime(up),
		isLagging = Lag.IsLagging,
		sustainedSec = Lag.SustainedSec,
		isResetting = Lag.IsResetting,
		lastAlertAt = lastAlertAt,
		autoResetOnLag = (mcfg().autoResetOnLag == true),
		maxUptimeResetHours = tonumber(mcfg().maxUptimeResetHours) or 0,
	}
end

function Lag.Tick()
	local pingMs = Lag.GetPingMs()
	local physFps = Lag.GetPhysicsFps()
	local upSec = Lag.GetUptimeSeconds()
	local upStr = Lag.FormatUptime(upSec)

	Lag.LastPing = pingMs
	Lag.LastFps = physFps
	Lag.LastUptime = upSec

	local m = mcfg()
	if not m.lagDetectEnabled then
		lagStartAt = nil
		Lag.IsLagging = false
		Lag.SustainedSec = 0
	else
		local pingHigh = pingMs >= (m.lagPingThreshold or 500)
		local fpsLimit = m.lagFpsThreshold or 0
		local fpsLow = (fpsLimit > 0 and physFps > 0 and physFps <= fpsLimit)
		local laggingNow = pingHigh or fpsLow

		if laggingNow then
			local now = os.clock()
			if not lagStartAt then
				lagStartAt = now
			end
			local sustained = math.floor(now - lagStartAt)
			Lag.IsLagging = true
			Lag.SustainedSec = sustained

			local needSec = m.lagDuration or 20
			local cooldown = m.lagCooldown or 600
			local cooldownReady = (lastAlertAt == 0) or ((now - lastAlertAt) >= cooldown)

			if sustained >= needSec and not alertInFlight and cooldownReady then
				alertInFlight = true
				lastAlertAt = now
				log("Ban", string.format("Server lag detected (Ping: %dms, PhysFPS: %d, %ds) — sending 3x Discord alert", pingMs, physFps, sustained))
				if G.Notify then
					G.Notify("Server Lag Detected", string.format("Ping %dms · PhysFPS %d — alerting Discord 3x!", pingMs, physFps), "err")
				end
				local pCount = #Players:GetPlayers()
				local maxP = m.maxPlayers or 6
				local shouldAutoReset = (m.autoResetOnLag == true)
				Env.tSpawn(function()
					local hook = G.Monitor.Webhook
					if hook then
						pcall(function()
							hook.SendLagAlertBurst(pingMs, physFps, upStr, sustained, pCount, maxP, false)
						end)
					end
					if shouldAutoReset and G.State.alive and not Lag.IsResetting then
						Env.tWait(2)
						if G.State.alive and not Lag.IsResetting then
							Lag.ResetServer(nil, string.format("sustained lag (%dms)", pingMs))
						end
					end
					alertInFlight = false
				end)
			end
		else
			lagStartAt = nil
			Lag.IsLagging = false
			Lag.SustainedSec = 0
		end
	end

	-- Scheduled max-uptime reset (independent of lagDetectEnabled)
	local maxHrs = tonumber(m.maxUptimeResetHours) or 0
	if maxHrs > 0 and upSec >= (maxHrs * 3600) and not Lag.IsResetting then
		local now = os.clock()
		local upCooldown = math.max(1800, m.lagCooldown or 600)
		if lastUptimeResetAt == 0 or (now - lastUptimeResetAt) >= upCooldown then
			lastUptimeResetAt = now
			log("Ban", string.format("Server uptime reached %dh (%s) — starting scheduled VIP server reset", maxHrs, upStr))
			if G.Notify then
				G.Notify("Scheduled Server Reset", "Server uptime reached " .. tostring(maxHrs) .. "h — resetting VIP server.", "warn")
			end
			Lag.ResetServer(nil, string.format("max uptime (%dh)", maxHrs))
		end
	end

	return Lag.GetSnapshot()
end

function Lag.SendTestAlert()
	if alertInFlight then
		return false, "Alert already sending"
	end
	if not G.IsMonitorWebhookConfigured() then
		return false, "Monitor webhook not configured"
	end

	alertInFlight = true
	local pingMs = Lag.GetPingMs()
	local physFps = Lag.GetPhysicsFps()
	local upStr = Lag.FormatUptime(Lag.GetUptimeSeconds())
	Lag.LastPing = pingMs
	Lag.LastFps = physFps
	local pCount = #Players:GetPlayers()
	local maxP = mcfg().maxPlayers or 6

	local okCall, okRes, msg = pcall(function()
		return G.Monitor.Webhook.SendLagAlertBurst(pingMs, physFps, upStr, 0, pCount, maxP, true)
	end)
	alertInFlight = false

	if not okCall then
		return false, tostring(okRes)
	end
	return okRes, okRes and "Sent 3 test lag pings!" or tostring(msg)
end

function Lag.ResetServer(forceAutoLeave, reasonText)
	if Lag.IsResetting then
		return false, "Reset already in progress"
	end

	local m = mcfg()
	local autoLeave = m.autoLeaveOnReset == true
	if forceAutoLeave ~= nil then
		autoLeave = (forceAutoLeave == true)
	end

	local targets = {}
	local players = Players:GetPlayers()
	for i = 1, #players do
		local p = players[i]
		if p ~= LP then
			targets[#targets + 1] = p.Name
		end
	end

	if m.dryRun == true then
		local dryMsg = string.format("[DRY RUN] Would kick %d player(s)%s", #targets, autoLeave and " and leave server" or "")
		log("Ban", dryMsg)
		return true, dryMsg
	end

	Lag.IsResetting = true
	G.Monitor.State.IsResetting = true
	pcall(function()
		G.Monitor.Engine.Stop(true)
	end)
	log("Ban", string.format("VIP server reset started — kicking %d player(s)%s", #targets, autoLeave and " then leaving" or ""))
	notifyUI()

	Env.tSpawn(function()
		local hook = G.Monitor.Webhook
		local chat = G.Monitor.Chat

		if hook and G.IsMonitorWebhookConfigured() then
			pcall(function()
				hook.SendServerResetNotification(#targets, autoLeave, reasonText)
			end)
		end

		if m.announceResetInChat and #targets > 0 and chat then
			local notice = "Server is lagging! Kicking everyone to reset VIP server — please rejoin in 15s!"
			if type(reasonText) == "string" and reasonText ~= "" then
				notice = "Server reset (" .. reasonText .. ")! Kicking everyone to refresh VIP server — please rejoin in 15s!"
			end
			pcall(function()
				chat.SendMessage(notice)
			end)
		end

		-- Up to 2 sweeps using fast 1s chat queue (never /ban, never touches KickHistory)
		for _ = 1, 2 do
			if not G.State.alive then
				break
			end
			local curList = Players:GetPlayers()
			local sweepTargets = {}
			for i = 1, #curList do
				local p = curList[i]
				if p ~= LP then
					sweepTargets[#sweepTargets + 1] = p.Name
				end
			end
			if #sweepTargets == 0 then
				break
			end

			for i = 1, #sweepTargets do
				if not G.State.alive then
					break
				end
				if chat then
					pcall(function()
						chat.SendMessage("/kick " .. sweepTargets[i])
					end)
				end
			end

			local waitStart = os.clock()
			while (os.clock() - waitStart) < 6 and G.State.alive do
				if #Players:GetPlayers() <= 1 then
					break
				end
				Env.tWait(0.5)
			end
		end

		local remaining = math.max(0, #Players:GetPlayers() - 1)
		log("Info", string.format("Server reset sweep finished (%d other player(s) remaining)", remaining))

		if autoLeave and G.State.alive then
			local armRejoin = (m.autoRejoin == true) and (m.autoRejoinAfterReset == true) and G.Monitor and G.Monitor.Rejoin
			if armRejoin and type(G.Monitor.Rejoin.MarkResetDisconnect) == "function" then
				pcall(G.Monitor.Rejoin.MarkResetDisconnect)
			end
			if hook and G.IsMonitorWebhookConfigured() then
				pcall(function()
					hook.SendServerResetCompleteNotification(remaining, true)
				end)
			end
			Env.tWait(0.5)
			pcall(function()
				LP:Kick("HiveMind: VIP server reset complete — rejoin your VIP link.")
			end)
		elseif hook and G.IsMonitorWebhookConfigured() then
			pcall(function()
				hook.SendServerResetCompleteNotification(remaining, false)
			end)
		end

		Lag.IsResetting = false
		G.Monitor.State.IsResetting = false
		notifyUI()
	end)

	return true, string.format("Kicking %d player(s)%s", #targets, autoLeave and " & leaving..." or "...")
end

G.Monitor.Lag = Lag
return Lag
