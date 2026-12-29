-- monitor/engine.lua — Unified VIP Server Monitor state, ban verification, scan loop, and player events.
local G = _G.BlueHiveSync
local Players = G.Services.Players
local LP = G.Account.LP
local Env = G.Env
local U = G.Util

local State = {
	IsRunning = false,
	PlayerJoinTimes = {},
	BannedPlayers = {},
	KickedTimeouts = {},
	CheckedPlayers = {},
	LastScanResults = {},
	PendingBans = {},
	NoHiveDataSince = {},
}

local Engine = {}

local function mcfg()
	return G.Config.monitor
end

local function Logger()
	return G.Monitor.Logger
end

local function Scanner()
	return G.Monitor.Scanner
end

local function Chat()
	return G.Monitor.Chat
end

local function Webhook()
	return G.Monitor.Webhook
end

local function log(actionType, msg)
	local L = Logger()
	if L then
		L.Log(actionType, msg)
	end
end

local function notifyUI()
	if G.UI and type(G.UI.UpdateMonitor) == "function" then
		pcall(G.UI.UpdateMonitor)
	end
end

function State.Log(actionType, msg)
	log(actionType, msg)
end

function State.GetActionLog()
	local L = Logger()
	return L and L.Buffer or {}
end

function State.IsPlayerInServer(playerName)
	local list = Players:GetPlayers()
	for i = 1, #list do
		if list[i].Name == playerName then
			return true
		end
	end
	return false
end

function Engine.ScanOnly()
	local scan = Scanner()
	if not scan then
		return {}
	end
	State.LastScanResults = scan.ScanAllHives()
	notifyUI()
	return State.LastScanResults
end

function Engine.ExecuteBanWithVerification(playerName, reason, maxRetries, timeout, manualOverride)
	maxRetries = maxRetries or 3
	timeout = timeout or 10

	if not State.IsPlayerInServer(playerName) then
		log("Ban", playerName .. " is not in server (already left or doesn't exist)")
		return true, "Not in server"
	end

	local m = mcfg()
	local chat = Chat()
	local hook = Webhook()
	local isMobile = chat.IsMobile()
	local initialTimeout = isMobile and 3 or timeout

	State.PendingBans[playerName] = {
		startTime = os.clock(),
		reason = reason,
		attempts = 0,
		verified = false,
	}

	for attempt = 1, maxRetries do
		if (not manualOverride and not State.IsRunning) or not G.State.alive then
			State.PendingBans[playerName] = nil
			return false, "Monitor stopped"
		end

		State.PendingBans[playerName].attempts = attempt

		local success, method
		if m.useKick then
			success, method = chat.SendKickCommand(playerName)
		else
			success, method = chat.SendBanCommand(playerName)
		end

		local cmdType = m.useKick and "Kick" or "Ban"
		if success then
			log("Ban", string.format("%s command sent for %s (attempt %d/%d) via %s", cmdType, playerName, attempt, maxRetries, tostring(method)))
		else
			log("Error", "Failed to send " .. string.lower(cmdType) .. " command: " .. tostring(method))
			if isMobile and attempt == 1 then
				break
			end
		end

		local waitTimeout = (attempt == 1 and isMobile) and initialTimeout or timeout
		local waitStart = os.clock()
		while (os.clock() - waitStart) < waitTimeout do
			if State.PendingBans[playerName] and State.PendingBans[playerName].verified then
				State.BannedPlayers[playerName] = {
					time = os.time(),
					reason = reason,
					verified = true,
					attempts = attempt,
				}
				State.PendingBans[playerName] = nil
				return true, "Verified (player left)"
			end

			if not State.IsPlayerInServer(playerName) then
				State.BannedPlayers[playerName] = {
					time = os.time(),
					reason = reason,
					verified = true,
					attempts = attempt,
				}
				State.PendingBans[playerName] = nil
				log("BanVerified", playerName .. " is no longer in server (confirmed)")
				return true, "Verified (not in server)"
			end

			Env.tWait(0.5)
		end

		if isMobile then
			break
		end

		if attempt < maxRetries then
			log("BanFailed", string.format("%s still in server after attempt %d, retrying...", playerName, attempt))
		end
	end

	-- Mobile fallback: notify via dedicated Monitor webhook with @mention + tap-to-copy command
	if isMobile then
		local webhookOk = G.IsMonitorWebhookConfigured() and hook ~= nil
		if webhookOk then
			log("Mobile", "VIM removal did not work for " .. playerName .. ", sending webhook alert")
		else
			log("Mobile", "VIM removal did not work for " .. playerName .. " (webhook not configured)")
		end

		State.BannedPlayers[playerName] = {
			time = os.time(),
			reason = reason,
			mobileMode = true,
			webhookNotified = webhookOk,
			lastNotifyTime = webhookOk and os.time() or nil,
		}
		State.PendingBans[playerName] = nil

		if webhookOk then
			local hiveData = State.LastScanResults[playerName] or { totalBees = 0, giftedCount = 0, avgLevel = 0 }
			local checkResult = Scanner().CheckRequirements(hiveData)
			Env.tSpawn(function()
				hook.SendMobileBanNotification(playerName, hiveData, checkResult)
			end)
		end

		return false, webhookOk and "Mobile fallback (webhook notified)" or "Mobile fallback (webhook not configured)"
	end

	-- Desktop: all retries exhausted
	log("BanFailed", string.format("Failed to remove %s after %d attempts — player still in server!", playerName, maxRetries))
	State.BannedPlayers[playerName] = {
		time = os.time(),
		reason = reason,
		verified = false,
		attempts = maxRetries,
		failed = true,
	}
	State.PendingBans[playerName] = nil

	if hook and G.IsMonitorWebhookConfigured() then
		Env.tSpawn(function()
			hook.SendBanFailedNotification(playerName, reason, maxRetries)
		end)
	end

	return false, "Player still in server after " .. maxRetries .. " attempts"
end

function Engine.CheckPlayer(playerName, hiveData)
	local m = mcfg()
	local hook = Webhook()

	if G.IsWhitelisted(playerName) then
		log("Skip", playerName .. " is whitelisted")
		State.CheckedPlayers[playerName] = { passed = true, reason = "Whitelisted" }
		return true, "Whitelisted"
	end

	if State.BannedPlayers[playerName] then
		return false, "Already banned"
	end
	if State.KickedTimeouts[playerName] then
		return false, "Already kicked (scan timeout)"
	end
	if State.PendingBans[playerName] then
		return false, "Ban already in progress"
	end

	local joinTime = State.PlayerJoinTimes[playerName]
	if joinTime then
		local elapsed = os.clock() - joinTime
		if elapsed < (m.gracePeriod or 20) then
			local remaining = math.ceil((m.gracePeriod or 20) - elapsed)
			log("Skip", playerName .. " in grace period (" .. remaining .. "s remaining)")
			return true, "Grace period"
		end
	end

	local checkResult = Scanner().CheckRequirements(hiveData)
	if checkResult.passes then
		log("Pass", playerName .. ": " .. checkResult.reason)
		State.CheckedPlayers[playerName] = {
			passed = true,
			reason = checkResult.reason,
			details = checkResult.details,
		}
		return true, checkResult.reason
	end

	log("Ban", playerName .. ": " .. checkResult.reason)

	if not m.dryRun then
		State.BannedPlayers[playerName] = {
			time = os.time(),
			reason = checkResult.reason,
			pending = true,
			verified = false,
		}

		local hiveDataRef = hiveData
		local checkResultRef = checkResult

		Env.tSpawn(function()
			local success, verifyResult = Engine.ExecuteBanWithVerification(playerName, checkResultRef.reason, 3, 10)
			if success then
				log("BanVerified", playerName .. ": " .. verifyResult)
				if State.BannedPlayers[playerName] and State.BannedPlayers[playerName].pending then
					State.BannedPlayers[playerName].pending = nil
					State.BannedPlayers[playerName].verified = true
				end
				if hook and G.IsMonitorWebhookConfigured() then
					hook.SendBanNotification(playerName, hiveDataRef, checkResultRef)
				end
			else
				log("BanFailed", playerName .. ": " .. verifyResult)
			end
			notifyUI()
		end)
	else
		local cmd = m.useKick and "/kick" or "/ban"
		log("Ban", "[DRY RUN] Would send: " .. cmd .. " " .. playerName)
		State.BannedPlayers[playerName] = {
			time = os.time(),
			reason = checkResult.reason,
			details = checkResult.details,
			dryRun = true,
		}
	end

	return false, checkResult.reason
end

function Engine.ManualBan(playerName)
	local target = U.trim(playerName)
	if target == "" then
		return false, "Enter a username first"
	end
	if string.lower(target) == string.lower(LP.Name) then
		return false, "Cannot target yourself"
	end
	if G.IsWhitelisted(target) then
		log("Error", "Cannot ban whitelisted player: " .. target)
		return false, "Player is whitelisted"
	end

	local m = mcfg()
	log("Ban", "Manual removal initiated: " .. target)

	if not m.dryRun then
		State.BannedPlayers[target] = {
			time = os.time(),
			reason = "Manual action",
			pending = true,
			verified = false,
		}
		notifyUI()

		Env.tSpawn(function()
			local success, verifyResult = Engine.ExecuteBanWithVerification(target, "Manual action", 3, 10, true)
			if success then
				log("BanVerified", "Manual removal succeeded: " .. target .. " - " .. verifyResult)
			else
				log("BanFailed", "Manual removal failed: " .. target .. " - " .. verifyResult)
			end
			notifyUI()
		end)
		return true, (m.useKick and "Kick" or "Ban") .. " initiated (verifying...)"
	else
		local cmd = m.useKick and "/kick" or "/ban"
		log("Ban", "[DRY RUN] Would send: " .. cmd .. " " .. target)
		State.BannedPlayers[target] = {
			time = os.time(),
			reason = "Manual action",
			dryRun = true,
		}
		notifyUI()
		return true, "DRY RUN"
	end
end

function Engine.RunCycle()
	local m = mcfg()
	local hook = Webhook()
	local scan = Scanner()

	State.LastScanResults = scan.ScanAllHives()

	local checkedCount = 0
	local passedCount = 0
	local failedCount = 0

	for playerName, hiveData in pairs(State.LastScanResults) do
		if playerName ~= LP.Name then
			checkedCount = checkedCount + 1
			local passed = Engine.CheckPlayer(playerName, hiveData)
			if passed then
				passedCount = passedCount + 1
			else
				failedCount = failedCount + 1
			end
		end
	end

	-- Mobile ban re-verification & periodic re-notify
	for playerName, banData in pairs(State.BannedPlayers) do
		if banData.mobileMode and not banData.verified then
			if not State.IsPlayerInServer(playerName) then
				banData.verified = true
				log("BanVerified", playerName .. " has left the server")
				if hook and G.IsMonitorWebhookConfigured() then
					Env.tSpawn(function()
						hook.SendBanVerifiedNotification(playerName, "Player left server", 0)
					end)
				end
			elseif banData.webhookNotified and G.IsMonitorWebhookConfigured() then
				local elapsed = os.time() - (banData.lastNotifyTime or banData.time or os.time())
				local renotify = m.mobileRenotifyInterval or 300
				if elapsed >= renotify then
					local hiveData = State.LastScanResults[playerName]
					if hiveData then
						local checkResult = scan.CheckRequirements(hiveData)
						banData.lastNotifyTime = os.time()
						Env.tSpawn(function()
							hook.SendMobileBanNotification(playerName, hiveData, checkResult)
						end)
						log("Mobile", "Re-sent webhook alert for " .. playerName .. " (still in server)")
					end
				end
			end
		end
	end

	-- Scan timeout: kick players with no hive data after gracePeriod + scanTimeout
	local scanTimeout = m.scanTimeout or 100
	local grace = m.gracePeriod or 20
	local players = Players:GetPlayers()
	for i = 1, #players do
		local player = players[i]
		if player ~= LP then
			local playerName = player.Name
			if not G.IsWhitelisted(playerName)
				and not State.BannedPlayers[playerName]
				and not State.KickedTimeouts[playerName]
			then
				local joinTime = State.PlayerJoinTimes[playerName]
				if joinTime and (os.clock() - joinTime) > grace then
					if not State.LastScanResults[playerName] then
						if not State.NoHiveDataSince[playerName] then
							State.NoHiveDataSince[playerName] = os.clock()
						end
						local missingFor = math.floor(os.clock() - State.NoHiveDataSince[playerName])
						if missingFor >= scanTimeout then
							log("Ban", string.format("%s: no hive data for %ds — kicking (scan timeout)", playerName, missingFor))
							if not m.dryRun then
								Env.tSpawn(function()
									local ok, err = Chat().SendKickCommand(playerName)
									if ok then
										log("BanVerified", "Kick command sent for " .. playerName .. " (scan timeout)")
									else
										log("BanFailed", "Failed to kick " .. playerName .. ": " .. tostring(err))
									end
									notifyUI()
								end)
							else
								log("Ban", "[DRY RUN] Would kick " .. playerName .. " for scan timeout")
							end
							State.KickedTimeouts[playerName] = {
								time = os.time(),
								elapsedSeconds = missingFor,
								reason = "No hive data (scan timeout)",
								dryRun = m.dryRun,
							}
							State.NoHiveDataSince[playerName] = nil
						end
					else
						State.NoHiveDataSince[playerName] = nil
					end
				end
			end
		end
	end

	notifyUI()
	return {
		checked = checkedCount,
		passed = passedCount,
		failed = failedCount,
	}
end

function Engine.Start()
	if State.IsRunning then
		log("Info", "Monitor already running")
		return false
	end

	-- Ensure all current players have a join timestamp
	local now = os.clock()
	local players = Players:GetPlayers()
	for i = 1, #players do
		local p = players[i]
		if p ~= LP and not State.PlayerJoinTimes[p.Name] then
			State.PlayerJoinTimes[p.Name] = now
		end
	end

	State.IsRunning = true
	log("Start", "Monitoring started")

	local hook = Webhook()
	if hook and G.IsMonitorWebhookConfigured() then
		Env.tSpawn(function()
			hook.SendStartNotification()
		end)
	end

	notifyUI()

	Env.tSpawn(function()
		while State.IsRunning and G.State.alive do
			local results = Engine.RunCycle()
			log("Scan", string.format("Scanned %d players: %d passed, %d failed", results.checked, results.passed, results.failed))

			local interval = math.max(1, (mcfg().checkInterval or 30))
			for _ = 1, interval do
				if not State.IsRunning or not G.State.alive then
					break
				end
				Env.tWait(1)
			end
		end
	end)

	return true
end

function Engine.Stop(silent)
	if not State.IsRunning then
		return false
	end

	State.IsRunning = false
	log("Stop", "Monitoring stopped")

	if not silent then
		local hook = Webhook()
		if hook and G.IsMonitorWebhookConfigured() then
			Env.tSpawn(function()
				hook.SendStopNotification()
			end)
		end
	end

	notifyUI()
	return true
end

function Engine.Toggle()
	if State.IsRunning then
		return Engine.Stop(false)
	end
	return Engine.Start()
end

function Engine.GetStatus()
	local m = mcfg()
	local grace = m.gracePeriod or 20
	local now = os.clock()
	local inGrace = 0
	for _, jt in pairs(State.PlayerJoinTimes) do
		if (now - jt) < grace then
			inGrace = inGrace + 1
		end
	end
	local banned = 0
	for _ in pairs(State.BannedPlayers) do
		banned = banned + 1
	end
	local passed = 0
	for _ in pairs(State.CheckedPlayers) do
		passed = passed + 1
	end
	return {
		running = State.IsRunning,
		playersInGrace = inGrace,
		playersBanned = banned,
		playersPassed = passed,
		lastScan = State.LastScanResults,
	}
end

function Engine.Init()
	local L = Logger()
	if L then
		L.Init()
	end

	-- Reset runtime state cleanly
	State.IsRunning = false
	State.PlayerJoinTimes = {}
	State.BannedPlayers = {}
	State.KickedTimeouts = {}
	State.CheckedPlayers = {}
	State.LastScanResults = {}
	State.PendingBans = {}
	State.NoHiveDataSince = {}

	local now = os.clock()
	local list = Players:GetPlayers()
	for i = 1, #list do
		local p = list[i]
		if p ~= LP then
			State.PlayerJoinTimes[p.Name] = now
		end
	end

	local addConn = Players.PlayerAdded:Connect(function(player)
		if player == LP then
			return
		end
		State.PlayerJoinTimes[player.Name] = os.clock()
		log("PlayerJoin", player.Name .. " joined the server")

		if State.IsRunning and G.IsMonitorWebhookConfigured() then
			local count = #Players:GetPlayers()
			local maxP = mcfg().maxPlayers or 6
			Env.tSpawn(function()
				Webhook().SendPlayerJoinNotification(player.Name, count, maxP)
			end)
		end
		notifyUI()
	end)

	local remConn = Players.PlayerRemoving:Connect(function(player)
		if player == LP then
			return
		end
		local name = player.Name
		local hook = Webhook()

		if State.PendingBans[name] then
			State.PendingBans[name].verified = true
			State.PendingBans[name].leftAt = os.time()
			log("BanVerified", name .. " has left the server (removal confirmed)")
		end

		if State.BannedPlayers[name]
			and not State.BannedPlayers[name].verified
			and not State.BannedPlayers[name].pending
			and not State.PendingBans[name]
		then
			State.BannedPlayers[name].verified = true
			log("BanVerified", name .. " has left the server (removal confirmed)")
			if State.IsRunning and hook and G.IsMonitorWebhookConfigured() then
				local attempts = State.BannedPlayers[name].attempts or 0
				Env.tSpawn(function()
					hook.SendBanVerifiedNotification(name, "Player left server", attempts)
				end)
			end
		end

		if State.KickedTimeouts[name] then
			log("BanVerified", name .. " has left the server (scan timeout kick confirmed)")
			if State.IsRunning and hook and G.IsMonitorWebhookConfigured() then
				local elapsed = State.KickedTimeouts[name].elapsedSeconds
				Env.tSpawn(function()
					hook.SendKickConfirmedNotification(name, elapsed)
				end)
			end
		end

		local wasRemoved = State.BannedPlayers[name] or State.PendingBans[name] or State.KickedTimeouts[name]
		local joinTime = State.PlayerJoinTimes[name]
		local playtime = joinTime and math.floor(os.clock() - joinTime) or nil

		State.PlayerJoinTimes[name] = nil
		State.CheckedPlayers[name] = nil
		State.KickedTimeouts[name] = nil
		State.NoHiveDataSince[name] = nil
		State.LastScanResults[name] = nil
		log("PlayerLeave", name .. " left the server")

		if State.IsRunning and not wasRemoved and hook and G.IsMonitorWebhookConfigured() then
			Env.tSpawn(function()
				Env.tWait(0.1)
				local count = #Players:GetPlayers()
				local maxP = mcfg().maxPlayers or 6
				hook.SendPlayerLeaveNotification(name, count, maxP, playtime)
			end)
		end

		notifyUI()
	end)

	G.State.conns[#G.State.conns + 1] = addConn
	G.State.conns[#G.State.conns + 1] = remConn

	Engine.State = State
	return Engine
end

G.Monitor.State = State
G.Monitor.Engine = Engine
return Engine
