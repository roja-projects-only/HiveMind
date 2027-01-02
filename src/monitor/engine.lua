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
	KickHistory = {},
	IsResetting = false,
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

local function recordKick(playerName, reasonType, reason, hiveData, checkResult, wasBan)
	local prev = State.KickHistory[playerName]
	local count = (prev and prev.count or 0) + 1
	local entry = {
		count = count,
		reasonType = reasonType or (prev and prev.reasonType) or "requirements",
		lastReason = reason or (prev and prev.lastReason) or "",
		lastHive = hiveData or (prev and prev.lastHive) or nil,
		lastCheck = checkResult or (prev and prev.lastCheck) or nil,
		lastTime = os.time(),
		banned = (wasBan == true) or (prev and prev.banned == true) or false,
	}
	State.KickHistory[playerName] = entry
	return entry
end

local function shouldEscalate(playerName)
	local m = mcfg()
	if not m.banOnRejoin then
		return false
	end
	local hist = State.KickHistory[playerName]
	if not hist or hist.count < 1 then
		return false
	end
	return hist.reasonType == "requirements" or hist.reasonType == "manual"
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

function Engine.ExecuteBanWithVerification(playerName, reason, maxRetries, timeout, manualOverride, forceBan, forceKick)
	maxRetries = maxRetries or 3
	timeout = timeout or 8

	local m = mcfg()
	local chat = Chat()
	local hook = Webhook()
	local useBan = (forceKick ~= true) and ((forceBan == true) or (not m.useKick))
	local isEsc = (forceKick ~= true) and (forceBan == true)
	local actionName = useBan and "ban" or "kick"
	local cmdType = useBan and "Ban" or "Kick"

	if not State.IsPlayerInServer(playerName) then
		if manualOverride then
			local okCmd, method
			if useBan then
				okCmd, method = chat.SendBanCommand(playerName)
			else
				okCmd, method = chat.SendKickCommand(playerName)
			end
			if okCmd then
				log("Ban", string.format("Manual %s sent for %s via %s (not in server)", cmdType, playerName, tostring(method)))
				return true, "Sent (not in server)"
			end
			log("Error", "Failed to send manual " .. string.lower(cmdType) .. " command: " .. tostring(method))
			return false, "Send failed: " .. tostring(method)
		end
		log("Ban", playerName .. " is not in server (already left or doesn't exist)")
		return true, "Not in server"
	end

	local prevBan = State.BannedPlayers[playerName]
	local reasonType = (prevBan and prevBan.reasonType) or "requirements"
	local hiveRef = prevBan and prevBan.hiveData or State.LastScanResults[playerName]
	local checkRef = prevBan and prevBan.checkResult or nil
	local skipHistory = (reasonType == "lowest_stats")

	State.PendingBans[playerName] = {
		startTime = os.clock(),
		reason = reason,
		attempts = 0,
		verified = false,
		action = actionName,
		escalated = isEsc,
		reasonType = reasonType,
		hiveData = hiveRef,
		checkResult = checkRef,
		historyRecorded = skipHistory or (prevBan and prevBan.historyRecorded == true) or false,
	}

	for attempt = 1, maxRetries do
		if (not manualOverride and not State.IsRunning) or not G.State.alive then
			State.PendingBans[playerName] = nil
			return false, "Monitor stopped"
		end

		State.PendingBans[playerName].attempts = attempt

		local success, method
		if useBan then
			success, method = chat.SendBanCommand(playerName)
		else
			success, method = chat.SendKickCommand(playerName)
		end

		if success then
			log("Ban", string.format("%s command sent for %s (attempt %d/%d) via %s", cmdType, playerName, attempt, maxRetries, tostring(method)))
		else
			log("Error", "Failed to send " .. string.lower(cmdType) .. " command: " .. tostring(method))
		end

		local waitStart = os.clock()
		while (os.clock() - waitStart) < timeout do
			local pend = State.PendingBans[playerName]
			if pend and pend.verified then
				State.BannedPlayers[playerName] = {
					time = os.time(),
					reason = reason,
					verified = true,
					attempts = attempt,
					action = actionName,
					escalated = isEsc,
					reasonType = reasonType,
					hiveData = hiveRef,
					checkResult = checkRef,
					historyRecorded = pend.historyRecorded == true,
				}
				State.PendingBans[playerName] = nil
				return true, "Verified (player left)"
			end

			if not State.IsPlayerInServer(playerName) then
				local recorded = pend and pend.historyRecorded == true or false
				State.BannedPlayers[playerName] = {
					time = os.time(),
					reason = reason,
					verified = true,
					attempts = attempt,
					action = actionName,
					escalated = isEsc,
					reasonType = reasonType,
					hiveData = hiveRef,
					checkResult = checkRef,
					historyRecorded = recorded,
				}
				State.PendingBans[playerName] = nil
				log("BanVerified", playerName .. " is no longer in server (confirmed)")
				return true, "Verified (not in server)"
			end

			Env.tWait(0.5)
		end

		if attempt < maxRetries then
			log("BanFailed", string.format("%s still in server after attempt %d, retrying...", playerName, attempt))
		end
	end

	-- Unified fallback after all retries: alert Discord webhook with @mention + tap-to-copy command
	local webhookOk = G.IsMonitorWebhookConfigured() and hook ~= nil
	local pend = State.PendingBans[playerName]
	log("BanFailed", string.format("Failed to remove %s after %d attempts — player still in server!", playerName, maxRetries))
	State.BannedPlayers[playerName] = {
		time = os.time(),
		reason = reason,
		verified = false,
		attempts = maxRetries,
		failed = true,
		needsManualAction = true,
		webhookNotified = webhookOk,
		lastNotifyTime = webhookOk and os.time() or nil,
		action = actionName,
		escalated = isEsc,
		reasonType = reasonType,
		hiveData = hiveRef,
		checkResult = checkRef,
		historyRecorded = pend and pend.historyRecorded == true or false,
	}
	State.PendingBans[playerName] = nil

	if webhookOk then
		local hiveData = hiveRef or { totalBees = 0, giftedCount = 0, avgLevel = 0 }
		local checkResult = checkRef or Scanner().CheckRequirements(hiveData)
		Env.tSpawn(function()
			hook.SendMobileBanNotification(playerName, hiveData, checkResult, useBan)
		end)
		return false, "Auto-removal failed (webhook alerted)"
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

	local forceBan = shouldEscalate(playerName)
	local useBan = forceBan or (not m.useKick)
	local actionName = useBan and "ban" or "kick"

	log("Ban", playerName .. ": " .. checkResult.reason .. (forceBan and " (rejoined — escalating to /ban)" or ""))

	if not m.dryRun then
		State.BannedPlayers[playerName] = {
			time = os.time(),
			reason = checkResult.reason,
			pending = true,
			verified = false,
			action = actionName,
			escalated = forceBan,
			reasonType = "requirements",
			hiveData = hiveData,
			checkResult = checkResult,
			historyRecorded = false,
		}

		local hiveDataRef = hiveData
		local checkResultRef = checkResult

		Env.tSpawn(function()
			local success, verifyResult = Engine.ExecuteBanWithVerification(playerName, checkResultRef.reason, 3, 10, false, forceBan)
			if success then
				log("BanVerified", playerName .. ": " .. verifyResult)
				local bp = State.BannedPlayers[playerName]
				if bp then
					if bp.pending then
						bp.pending = nil
						bp.verified = true
					end
					if not bp.historyRecorded then
						recordKick(playerName, "requirements", checkResultRef.reason, hiveDataRef, checkResultRef, useBan)
						bp.historyRecorded = true
					end
				end
				if hook and G.IsMonitorWebhookConfigured() then
					hook.SendBanNotification(playerName, hiveDataRef, checkResultRef, useBan, forceBan)
				end
			else
				log("BanFailed", playerName .. ": " .. verifyResult)
			end
			notifyUI()
		end)
	else
		local cmd = useBan and "/ban" or "/kick"
		log("Ban", "[DRY RUN] Would send: " .. cmd .. " " .. playerName .. (forceBan and " (rejoined)" or ""))
		State.BannedPlayers[playerName] = {
			time = os.time(),
			reason = checkResult.reason,
			details = checkResult.details,
			dryRun = true,
			action = actionName,
			escalated = forceBan,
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
	local forceBan = shouldEscalate(target)
	local useBan = forceBan or (not m.useKick)
	local actionName = useBan and "ban" or "kick"
	log("Ban", "Manual " .. actionName .. " initiated: " .. target .. (forceBan and " (rejoined)" or ""))

	if not m.dryRun then
		State.BannedPlayers[target] = {
			time = os.time(),
			reason = forceBan and "Manual ban (rejoined)" or "Manual action",
			pending = true,
			verified = false,
			action = actionName,
			escalated = forceBan,
			reasonType = "manual",
			hiveData = State.LastScanResults[target],
			historyRecorded = false,
		}
		notifyUI()

		Env.tSpawn(function()
			local success, verifyResult = Engine.ExecuteBanWithVerification(target, forceBan and "Manual ban (rejoined)" or "Manual action", 3, 10, true, forceBan)
			if success then
				log("BanVerified", "Manual removal succeeded: " .. target .. " - " .. verifyResult)
				local bp = State.BannedPlayers[target]
				if bp then
					if bp.pending then
						bp.pending = nil
						bp.verified = true
					end
					if not bp.historyRecorded then
						recordKick(target, "manual", bp.reason, bp.hiveData, bp.checkResult, useBan)
						bp.historyRecorded = true
					end
				end
			else
				log("BanFailed", "Manual removal failed: " .. target .. " - " .. verifyResult)
			end
			notifyUI()
		end)
		return true, (useBan and "Ban" or "Kick") .. " initiated (verifying...)"
	else
		local cmd = useBan and "/ban" or "/kick"
		log("Ban", "[DRY RUN] Would send: " .. cmd .. " " .. target)
		State.BannedPlayers[target] = {
			time = os.time(),
			reason = forceBan and "Manual ban (rejoined)" or "Manual action",
			dryRun = true,
			action = actionName,
			escalated = forceBan,
		}
		notifyUI()
		return true, "DRY RUN"
	end
end

function Engine.GetLowestStatsPlayer(refreshScan)
	local scan = Scanner()
	if not scan then
		return nil, 0, 0
	end
	if refreshScan ~= false then
		State.LastScanResults = scan.ScanAllHives()
	end

	local candidates = {}
	local skippedUnscanned = 0
	local list = Players:GetPlayers()
	for i = 1, #list do
		local p = list[i]
		if p ~= LP then
			local pName = p.Name
			if not G.IsWhitelisted(pName) and not State.PendingBans[pName] then
				local hiveData = State.LastScanResults[pName]
				if hiveData and (hiveData.totalBees or 0) > 0 then
					local checkResult = scan.CheckRequirements(hiveData)
					candidates[#candidates + 1] = {
						playerName = pName,
						hiveData = hiveData,
						checkResult = checkResult,
						avgLevel = tonumber(hiveData.avgLevel) or 0,
						percentAtLevel = tonumber(checkResult.percentAtLevel) or 0,
						giftedCount = tonumber(hiveData.giftedCount) or 0,
						totalBees = tonumber(hiveData.totalBees) or 0,
					}
				else
					skippedUnscanned = skippedUnscanned + 1
				end
			end
		end
	end

	if #candidates == 0 then
		return nil, 0, skippedUnscanned
	end

	table.sort(candidates, function(a, b)
		if math.abs(a.avgLevel - b.avgLevel) > 0.0001 then
			return a.avgLevel < b.avgLevel
		end
		if math.abs(a.percentAtLevel - b.percentAtLevel) > 0.0001 then
			return a.percentAtLevel < b.percentAtLevel
		end
		if a.giftedCount ~= b.giftedCount then
			return a.giftedCount < b.giftedCount
		end
		if a.totalBees ~= b.totalBees then
			return a.totalBees < b.totalBees
		end
		return string.lower(a.playerName) < string.lower(b.playerName)
	end)

	return candidates[1], #candidates, skippedUnscanned
end

function Engine.KickLowestStats(targetOverride)
	local scan = Scanner()
	if not scan then
		return false, "Scanner unavailable"
	end

	local pick = nil
	local skipped = 0
	if type(targetOverride) == "string" and U.trim(targetOverride) ~= "" then
		local tName = U.trim(targetOverride)
		if string.lower(tName) == string.lower(LP.Name) then
			return false, "Cannot target yourself"
		end
		if G.IsWhitelisted(tName) then
			return false, tName .. " is whitelisted"
		end
		if not State.IsPlayerInServer(tName) then
			return false, tName .. " already left"
		end
		State.LastScanResults = scan.ScanAllHives()
		local hd = State.LastScanResults[tName]
		if hd then
			local cr = scan.CheckRequirements(hd)
			pick = {
				playerName = tName,
				hiveData = hd,
				checkResult = cr,
				avgLevel = tonumber(hd.avgLevel) or 0,
				percentAtLevel = tonumber(cr.percentAtLevel) or 0,
				giftedCount = tonumber(hd.giftedCount) or 0,
				totalBees = tonumber(hd.totalBees) or 0,
			}
		else
			return false, "No hive data for " .. tName
		end
	else
		pick, _, skipped = Engine.GetLowestStatsPlayer(true)
	end

	if not pick then
		if skipped > 0 then
			return false, string.format("No scanned non-whitelisted players (%d unscanned)", skipped)
		end
		return false, "No eligible non-whitelisted players"
	end

	local target = pick.playerName
	local m = mcfg()
	local reason = string.format(
		"Lowest hive stats (Avg %.1f · %.0f%% · %d bees)",
		pick.avgLevel,
		pick.percentAtLevel * 100,
		pick.totalBees
	)
	log("Ban", "Kick lowest stats initiated: " .. target .. " — " .. reason)

	if m.dryRun then
		log("Ban", "[DRY RUN] Would send: /kick " .. target .. " (" .. reason .. ")")
		State.BannedPlayers[target] = {
			time = os.time(),
			reason = reason,
			dryRun = true,
			action = "kick",
			escalated = false,
			reasonType = "lowest_stats",
			hiveData = pick.hiveData,
			checkResult = pick.checkResult,
			historyRecorded = true,
		}
		notifyUI()
		return true, string.format("[DRY RUN] Would kick %s (Avg %.1f)", target, pick.avgLevel)
	end

	State.BannedPlayers[target] = {
		time = os.time(),
		reason = reason,
		pending = true,
		verified = false,
		action = "kick",
		escalated = false,
		reasonType = "lowest_stats",
		hiveData = pick.hiveData,
		checkResult = pick.checkResult,
		historyRecorded = true,
	}
	notifyUI()

	local hiveRef = pick.hiveData
	local checkRef = pick.checkResult
	Env.tSpawn(function()
		local success, verifyResult = Engine.ExecuteBanWithVerification(target, reason, 3, 10, true, false, true)
		if success then
			log("BanVerified", "Lowest-stats kick succeeded: " .. target .. " - " .. verifyResult)
			local bp = State.BannedPlayers[target]
			if bp then
				bp.pending = nil
				bp.verified = true
				bp.historyRecorded = true
			end
			local hook = Webhook()
			if hook and G.IsMonitorWebhookConfigured() and type(hook.SendLowestStatsKickNotification) == "function" then
				hook.SendLowestStatsKickNotification(target, hiveRef, checkRef)
			end
		else
			log("BanFailed", "Lowest-stats kick failed: " .. target .. " - " .. verifyResult)
		end
		notifyUI()
	end)

	return true, string.format("Kicking %s (Avg %.1f)...", target, pick.avgLevel)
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

	-- Failed-removal re-verification & periodic webhook re-notify
	for playerName, banData in pairs(State.BannedPlayers) do
		if (banData.needsManualAction or banData.mobileMode) and not banData.verified then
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
						local forceBan = (banData.action == "ban") or (banData.escalated == true)
						banData.lastNotifyTime = os.time()
						Env.tSpawn(function()
							hook.SendMobileBanNotification(playerName, hiveData, checkResult, forceBan)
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
							local escalateTimeout = shouldEscalate(playerName)
							local useBan = escalateTimeout or (not m.useKick)
							local cmdLabel = useBan and "ban" or "kick"
							log("Ban", string.format("%s: no hive data for %ds — %sing (scan timeout%s)", playerName, missingFor, cmdLabel, escalateTimeout and ", rejoined" or ""))
							if not m.dryRun then
								Env.tSpawn(function()
									local ok, err
									if useBan then
										ok, err = Chat().SendBanCommand(playerName)
									else
										ok, err = Chat().SendKickCommand(playerName)
									end
									if ok then
										log("BanVerified", (useBan and "Ban" or "Kick") .. " command sent for " .. playerName .. " (scan timeout)")
									else
										log("BanFailed", "Failed to " .. cmdLabel .. " " .. playerName .. ": " .. tostring(err))
									end
									notifyUI()
								end)
							else
								log("Ban", "[DRY RUN] Would /" .. cmdLabel .. " " .. playerName .. " for scan timeout")
							end
							State.KickedTimeouts[playerName] = {
								time = os.time(),
								elapsedSeconds = missingFor,
								reason = "No hive data (scan timeout)",
								dryRun = m.dryRun,
								wasBan = useBan,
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
	State.KickHistory = {}
	State.IsResetting = false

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
		local name = player.Name
		State.PlayerJoinTimes[name] = os.clock()
		log("PlayerJoin", name .. " joined the server")

		-- Clear stale completed ban/kick guard so returning players are never skipped
		if not State.PendingBans[name] then
			local prev = State.BannedPlayers[name]
			if prev and not prev.pending then
				State.BannedPlayers[name] = nil
			end
		end

		local m = mcfg()
		if State.IsRunning and G.IsMonitorWebhookConfigured() then
			local count = #Players:GetPlayers()
			local maxP = m.maxPlayers or 6
			Env.tSpawn(function()
				Webhook().SendPlayerJoinNotification(name, count, maxP)
			end)
		end

		-- Immediate /ban escalation if a previously kicked player rejoins
		local hist = State.KickHistory[name]
		if hist
			and hist.count >= 1
			and not G.IsWhitelisted(name)
			and State.IsRunning
			and m.banOnRejoin
			and (hist.reasonType == "requirements" or hist.reasonType == "manual")
			and not State.PendingBans[name]
		then
			log("Ban", name .. " rejoined after previous removal — escalating to /ban")
			if m.dryRun then
				log("Ban", "[DRY RUN] Would send: /ban " .. name .. " (rejoined after kick)")
				State.BannedPlayers[name] = {
					time = os.time(),
					reason = "Rejoined after kick",
					dryRun = true,
					action = "ban",
					escalated = true,
				}
			else
				State.BannedPlayers[name] = {
					time = os.time(),
					reason = "Rejoined after kick",
					pending = true,
					verified = false,
					action = "ban",
					escalated = true,
					reasonType = hist.reasonType,
					hiveData = hist.lastHive,
					checkResult = hist.lastCheck,
					historyRecorded = false,
				}
				local histRef = hist
				Env.tSpawn(function()
					Env.tWait(1.5)
					if not State.IsRunning or not G.State.alive then
						return
					end
					if not State.IsPlayerInServer(name) or G.IsWhitelisted(name) then
						State.BannedPlayers[name] = nil
						return
					end
					local success, verifyResult = Engine.ExecuteBanWithVerification(name, "Rejoined after kick", 3, 10, false, true)
					if success then
						log("BanVerified", name .. " (rejoined ban): " .. verifyResult)
						histRef.banned = true
						local bp = State.BannedPlayers[name]
						if bp then
							if bp.pending then
								bp.pending = nil
								bp.verified = true
							end
							bp.historyRecorded = true
						end
						if G.IsMonitorWebhookConfigured() then
							Webhook().SendBanNotification(name, histRef.lastHive, histRef.lastCheck, true, true)
						end
					else
						log("BanFailed", name .. " (rejoined ban): " .. verifyResult)
					end
					notifyUI()
				end)
			end
		end

		notifyUI()
	end)

	local remConn = Players.PlayerRemoving:Connect(function(player)
		if player == LP then
			return
		end
		local name = player.Name

		-- During a VIP server reset sweep, clean up state silently without polluting KickHistory or leave alerts
		if State.IsResetting then
			State.PlayerJoinTimes[name] = nil
			State.CheckedPlayers[name] = nil
			State.KickedTimeouts[name] = nil
			State.NoHiveDataSince[name] = nil
			State.LastScanResults[name] = nil
			log("PlayerLeave", name .. " left the server (reset sweep)")
			notifyUI()
			return
		end

		local hook = Webhook()
		local pend = State.PendingBans[name]
		local bp = State.BannedPlayers[name]

		if pend then
			pend.verified = true
			pend.leftAt = os.time()
			if not pend.historyRecorded then
				recordKick(name, pend.reasonType, pend.reason, pend.hiveData, pend.checkResult, pend.action == "ban")
				pend.historyRecorded = true
				if bp then
					bp.historyRecorded = true
				end
			end
			log("BanVerified", name .. " has left the server (removal confirmed)")
		end

		if bp
			and not bp.verified
			and not bp.pending
			and not pend
		then
			bp.verified = true
			if not bp.dryRun and not bp.historyRecorded then
				recordKick(name, bp.reasonType, bp.reason, bp.hiveData, bp.checkResult, bp.action == "ban")
				bp.historyRecorded = true
			end
			log("BanVerified", name .. " has left the server (removal confirmed)")
			if State.IsRunning and hook and G.IsMonitorWebhookConfigured() then
				local attempts = bp.attempts or 0
				Env.tSpawn(function()
					hook.SendBanVerifiedNotification(name, "Player left server", attempts)
				end)
			end
		end

		local kt = State.KickedTimeouts[name]
		if kt then
			if not kt.dryRun then
				recordKick(name, "timeout", "No hive data (scan timeout)", nil, nil, kt.wasBan == true)
			end
			log("BanVerified", name .. " has left the server (scan timeout " .. (kt.wasBan and "ban" or "kick") .. " confirmed)")
			if State.IsRunning and hook and G.IsMonitorWebhookConfigured() then
				local elapsed = kt.elapsedSeconds
				local wasBan = kt.wasBan == true
				Env.tSpawn(function()
					hook.SendKickConfirmedNotification(name, elapsed, wasBan)
				end)
			end
		end

		local wasRemoved = bp or pend or kt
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
