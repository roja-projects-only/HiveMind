-- monitor/rejoin.lua — Opt-in Auto-Rejoin & Private Server Link handler (adapted from atlasbss for Delta Lua 5.1).
local G = _G.BlueHiveSync
local Players = G.Services.Players
local RS = G.Services.RS
local LP = G.Account.LP
local Env = G.Env
local U = G.Util

local function safeGetService(name)
	local ok, svc = pcall(function()
		return game:GetService(name)
	end)
	if ok then
		return svc
	end
	return nil
end

local GuiService = G.Services.GuiService or safeGetService("GuiService")
local TeleportService = safeGetService("TeleportService")
local ExperienceService = safeGetService("ExperienceService")
local StarterGui = safeGetService("StarterGui")
local RunService = G.Services.RunService or safeGetService("RunService")

local SAME_SERVER_ATTEMPTS = 3
local PUBLIC_SERVER_ATTEMPTS = 5
local MAX_DELAY = 60
local TELEPORT_TIMEOUT = 15
local PRIVATE_SERVER_TIMEOUT = 30
local ALT_RESET_ARM_SEC = 45

local WATCHER_SRC = "__REJOIN_WATCHER_SOURCE__"
local WATCHER_LOADER = "local s=%q loadstring(s)(s,%q,%q,%d,%d,%q,%s)"

local Rejoin = {
	IsRejoining = false,
	GaveUp = false,
	Initialized = false,
}

local teleportFailed = false
local pendingResetDisconnect = false
local pendingResetAt = 0
local lastResetNoticeAt = 0
local lastDgt = nil
local lastDgtChangedAt = 0

local function mcfg()
	return G.Config.monitor
end

local function log(actionType, msg)
	if G.Monitor and G.Monitor.Logger then
		G.Monitor.Logger.Log(actionType, msg)
	end
end

local function notify(title, msg, kind)
	if G.Notify then
		pcall(G.Notify, title, msg, kind or "info")
	end
end

local function notifyUI()
	if G.UI and type(G.UI.UpdateMonitor) == "function" then
		pcall(G.UI.UpdateMonitor)
	end
end

local function findExecFn(names)
	local env = (type(getgenv) == "function" and getgenv()) or nil
	for i = 1, #names do
		local n = names[i]
		if env and type(env[n]) == "function" then
			return env[n]
		end
		if type(_G[n]) == "function" then
			return _G[n]
		end
	end
	return nil
end

local function getClearQueueFn()
	return findExecFn({
		"clear_teleport_queue",
		"clearteleportqueue",
		"clearqueueonteleport",
	})
end

local function getQueueFn()
	return findExecFn({
		"queue_on_teleport",
		"queueonteleport",
		"queueteleport",
	})
end

local function getLoaderCommand()
	local url = (G.Const and G.Const.LOADER_URL) or "https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/main.lua"
	return 'loadstring(game:HttpGet("' .. url .. '"))()'
end

local function waitWhile(pred, timeoutSec)
	local limit = tonumber(timeoutSec) or 2
	local deadline = os.clock() + limit
	while pred() do
		if os.clock() >= deadline then
			return false
		end
		if RunService and RunService.Heartbeat then
			RunService.Heartbeat:Wait()
		else
			Env.tWait(0.1)
		end
	end
	return true
end

local function readErrorCode()
	if not GuiService then
		return 0
	end
	local ok, val = pcall(function()
		return GuiService:GetErrorCode().Value
	end)
	if ok and type(val) == "number" then
		return val
	end
	return 0
end

local function readIsPrivateServer()
	local ok, id = pcall(function()
		return game.PrivateServerId
	end)
	return ok and type(id) == "string" and id ~= ""
end

local function recordTelemetryEvent(ev)
	if G.Telemetry and type(G.Telemetry.recordRejoinEvent) == "function" then
		pcall(G.Telemetry.recordRejoinEvent, ev)
	end
end

function Rejoin.ParseLinkCode(link)
	if type(link) ~= "string" then
		return nil, "invalid"
	end
	local trimmed = U.trim(link)
	if trimmed == "" then
		return nil, "empty"
	end
	local code = string.match(trimmed, "[?&]privateServerLinkCode=([%w_%-]+)")
		or string.match(trimmed, "[?&]linkCode=([%w_%-]+)")
		or string.match(trimmed, "^(%d+)$")
	if code and code ~= "" then
		return code, nil
	end
	if string.find(trimmed, "share", 1, true) and string.find(trimmed, "code=", 1, true) then
		return nil, "share_link"
	end
	return nil, "invalid"
end

function Rejoin.ValidateLink(link, notifyOnError)
	local code, errKind = Rejoin.ParseLinkCode(link)
	if code then
		return true, code, nil
	end
	if errKind == "empty" then
		return true, nil, nil
	end
	local msg = "Private server link must contain privateServerLinkCode= (or a numeric code)."
	if errKind == "share_link" then
		msg = "Open this link in a browser first and copy the URL that has privateServerLinkCode in it."
	end
	if notifyOnError then
		notify("Private Server", msg, "err")
	end
	return false, nil, msg
end

function Rejoin.FlushBeforeTeleport(targetKind)
	local ST = G.State
	if ST then
		ST.rejoinStartedAt = os.time()
		ST.rejoinTarget = tostring(targetKind or "vip")
		local monRunning = (G.Monitor and G.Monitor.State and G.Monitor.State.IsRunning == true)
		if monRunning then
			ST.wasMonitorRunning = true
		end
	end
	if G.Telemetry and type(G.Telemetry.saveBuf) == "function" then
		pcall(G.Telemetry.saveBuf)
	end
	if type(G.SaveRuntimeState) == "function" then
		pcall(G.SaveRuntimeState)
	end
end

local function queueLoaderAndWatcher(linkCode)
	local m = mcfg()
	if not m.autoRejoinQueueLoader then
		return
	end
	local clearFn = getClearQueueFn()
	if clearFn then
		pcall(clearFn)
	end
	local queueFn = getQueueFn()
	if not queueFn then
		return
	end
	local loaderCmd = getLoaderCommand()
	pcall(queueFn, loaderCmd)

	local placeholder = "__REJOIN_" .. "WATCHER_SOURCE__"
	if type(WATCHER_SRC) == "string" and WATCHER_SRC ~= "" and WATCHER_SRC ~= placeholder and type(linkCode) == "string" and linkCode ~= "" then
		local fbStr = (m.autoRejoinPublicFallback == true) and "true" or "false"
		local okFmt, watcherCmd = pcall(
			string.format,
			WATCHER_LOADER,
			WATCHER_SRC,
			WATCHER_LOADER,
			loaderCmd,
			PUBLIC_SERVER_ATTEMPTS,
			game.PlaceId,
			linkCode,
			fbStr
		)
		if okFmt and watcherCmd then
			pcall(queueFn, watcherCmd)
		end
	end
end

function Rejoin.JoinPrivateServer(opts)
	local m = mcfg()
	local link = (opts and opts.link) or m.privateServerLink or ""
	if U.trim(link) == "" then
		notify("Private Server", "Add a private server link in Config first.", "err")
		return false, "Missing private server link"
	end
	local code, errKind = Rejoin.ParseLinkCode(link)
	if not code then
		local msg = (errKind == "share_link")
			and "Open this link in a browser first and copy the URL that has privateServerLinkCode in it."
			or "The link needs to have privateServerLinkCode in it."
		notify("Private Server", msg, "err")
		return false, msg
	end
	if not ExperienceService then
		local msg = "ExperienceService unavailable in this executor."
		notify("Private Server", msg, "err")
		return false, msg
	end

	Rejoin.FlushBeforeTeleport("vip")
	queueLoaderAndWatcher(code)
	log("Info", "Launching private server (placeId " .. tostring(game.PlaceId) .. ")")

	local ok, res = pcall(function()
		return ExperienceService:LaunchExperience({
			placeId = game.PlaceId,
			linkCode = code,
		})
	end)

	if ok and type(res) == "string" and res ~= "" and TeleportService then
		pcall(function()
			TeleportService:TeleportToPlaceInstance(game.PlaceId, res, LP)
		end)
	end

	if not ok then
		local errMsg = "Failed to join private server: " .. tostring(res)
		log("Error", errMsg)
		notify("Private Server", errMsg, "err")
		return false, errMsg
	end

	return true, "Joining private server..."
end

local function tryTeleportLoop(attempts, targetKind, teleportFn)
	local retryDelay = 5
	for i = 1, attempts do
		if not G.State.alive then
			return false
		end
		Env.tWait(retryDelay)
		retryDelay = math.min(retryDelay * 2, MAX_DELAY)

		if not mcfg().autoRejoin then
			return false
		end
		if TeleportService then
			pcall(function()
				TeleportService:TeleportCancel()
			end)
		end
		teleportFailed = false
		Rejoin.FlushBeforeTeleport(targetKind)
		log("Info", string.format("Rejoin attempt %d/%d (%s)", i, attempts, targetKind))

		local ok, err = pcall(teleportFn)
		if ok then
			waitWhile(function()
				return not teleportFailed and G.State.alive
			end, TELEPORT_TIMEOUT)
		else
			log("Error", "Rejoin teleport failed: " .. tostring(err))
		end
	end
	return false
end

function Rejoin.MarkResetDisconnect()
	pendingResetDisconnect = true
	pendingResetAt = os.clock()
	recordTelemetryEvent({
		kind = "lag_reset",
		reason = "VIP server lag/uptime reset",
	})
	Rejoin.FlushBeforeTeleport("vip")
	log("Info", "VIP Lag-Reset handshake armed — will auto-rejoin fresh server after cooldown")
end

local function sendDisconnectWebhook(errText, errCode, willRejoin)
	local m = mcfg()
	if m.autoRejoinNotifyWebhook ~= true or not G.IsMonitorWebhookConfigured() then
		return
	end
	local hook = G.Monitor and G.Monitor.Webhook
	if not hook or type(hook.SendDisconnectNotification) ~= "function" then
		return
	end
	local fieldName = (G.Live and G.Live.field) or "Unknown"
	local blessing = (G.Live and G.Live.blessing) or 0
	pcall(hook.SendDisconnectNotification, errText, errCode, willRejoin, fieldName, blessing)
end

function Rejoin.TriggerRejoin(errText, opts)
	if Rejoin.IsRejoining or Rejoin.GaveUp then
		return false, "Rejoin already active"
	end
	opts = opts or {}
	local m = mcfg()
	local isReset = (opts.isReset == true)
	local isAltFollow = (opts.isAltFollow == true)
	local evKind = opts.kind or (isReset and "lag_reset" or (isAltFollow and "alt_follow" or "disconnect"))
	local errCode = tonumber(opts.code) or readErrorCode()
	local reasonStr = tostring(errText or "Disconnected")

	Rejoin.IsRejoining = true
	notifyUI()

	recordTelemetryEvent({
		kind = evKind,
		code = errCode > 0 and errCode or nil,
		reason = reasonStr,
	})
	Rejoin.FlushBeforeTeleport("vip")

	Env.tSpawn(function()
		sendDisconnectWebhook(reasonStr, errCode, true)

		if isReset then
			local delaySec = tonumber(m.autoRejoinResetDelaySec) or 15
			log("Info", string.format("Waiting %ds for Roblox to close laggy VIP server...", delaySec))
			Env.tWait(delaySec)
		elseif isAltFollow then
			local delaySec = tonumber(m.altFollowResetDelaySec) or 20
			log("Info", string.format("Alt-Follow-Reset: waiting %ds for fresh VIP server...", delaySec))
			Env.tWait(delaySec)
		end

		local placeId = game.PlaceId
		local jobId = game.JobId
		local linkCode = Rejoin.ParseLinkCode(m.privateServerLink or "")

		if linkCode then
			queueLoaderAndWatcher(linkCode)
			teleportFailed = false
			local okVip = Rejoin.JoinPrivateServer({ link = m.privateServerLink })
			if okVip then
				waitWhile(function()
					return not teleportFailed and G.State.alive
				end, PRIVATE_SERVER_TIMEOUT)
			end
		else
			queueLoaderAndWatcher(nil)
		end

		if not isReset and not isAltFollow and TeleportService and jobId and jobId ~= "" then
			tryTeleportLoop(SAME_SERVER_ATTEMPTS, "same_server", function()
				TeleportService:TeleportToPlaceInstance(placeId, jobId, LP)
			end)
		end

		if m.autoRejoinPublicFallback == true and TeleportService then
			tryTeleportLoop(PUBLIC_SERVER_ATTEMPTS, "public", function()
				TeleportService:Teleport(placeId, LP)
			end)
		end

		Rejoin.GaveUp = true
		Rejoin.IsRejoining = false
		if TeleportService then
			pcall(function()
				TeleportService:TeleportCancel()
			end)
		end
		log("Error", "Auto-rejoin exhausted all attempts — stopping.")
		if StarterGui then
			pcall(function()
				StarterGui:SetCore("DevConsoleVisible", true)
			end)
		end
		notifyUI()
	end)

	return true, "Rejoin started"
end

function Rejoin.RejoinNow()
	Rejoin.GaveUp = false
	local linkCode = Rejoin.ParseLinkCode(mcfg().privateServerLink or "")
	if linkCode then
		return Rejoin.JoinPrivateServer()
	end
	if not TeleportService then
		return false, "TeleportService unavailable"
	end
	Rejoin.FlushBeforeTeleport("same_server")
	queueLoaderAndWatcher(nil)
	local ok, err = pcall(function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
	end)
	if not ok then
		return false, tostring(err)
	end
	return true, "Rejoining current server..."
end

function Rejoin.HandlePostRejoinBoot()
	local ST = G.State
	if not ST or ST.rejoinedFromHiveMind ~= true then
		return
	end
	local downtime = tonumber(ST.rejoinDowntimeSec) or 0
	local isPrivate = readIsPrivateServer()
	local targetLbl = isPrivate and "vip" or ((ST.rejoinTarget ~= "" and ST.rejoinTarget) or "public")

	recordTelemetryEvent({
		kind = "rejoin",
		target = targetLbl,
		downtimeSec = downtime,
		reason = isPrivate and "Returned to private server" or "Returned to server",
	})

	local m = mcfg()
	if ST.wasMonitorRunning == true and m.autoResumeMonitor == true then
		if G.Monitor and G.Monitor.Engine and G.Monitor.State and not G.Monitor.State.IsRunning then
			log("Start", "Resuming VIP Server Monitor after rejoin")
			pcall(G.Monitor.Engine.Start)
		end
	end

	if m.autoRejoinNotifyWebhook == true and G.IsMonitorWebhookConfigured() then
		local hook = G.Monitor and G.Monitor.Webhook
		if hook and type(hook.SendRejoinSuccessNotification) == "function" then
			local pCount = #Players:GetPlayers()
			local maxP = m.maxPlayers or 6
			Env.tSpawn(function()
				pcall(hook.SendRejoinSuccessNotification, downtime, isPrivate, pCount, maxP)
			end)
		end
	end

	log("Info", string.format("Rejoin complete (%s, downtime %ds)", targetLbl, downtime))
	ST.rejoinedFromHiveMind = false
	ST.rejoinStartedAt = 0
	ST.wasMonitorRunning = false
	if type(G.SaveRuntimeState) == "function" then
		pcall(G.SaveRuntimeState)
	end
end

function Rejoin.TickWatchdog()
	local m = mcfg()
	if m.freezeWatchdogEnabled ~= true or m.autoRejoin ~= true then
		lastDgt = nil
		lastDgtChangedAt = 0
		return
	end
	if Rejoin.IsRejoining or (G.Monitor and G.Monitor.Lag and G.Monitor.Lag.IsResetting) then
		return
	end
	local ok, dgt = pcall(function()
		return workspace.DistributedGameTime
	end)
	if not ok or type(dgt) ~= "number" or dgt ~= dgt then
		return
	end
	local now = os.clock()
	if lastDgt == nil or dgt ~= lastDgt then
		lastDgt = dgt
		lastDgtChangedAt = now
		return
	end
	local stalledSec = now - lastDgtChangedAt
	local limit = tonumber(m.freezeWatchdogSec) or 90
	if stalledSec >= limit then
		local msg = string.format("Soft-freeze / silent stall (%ds)", math.floor(stalledSec))
		log("Error", msg)
		lastDgtChangedAt = now
		Rejoin.TriggerRejoin(msg, { kind = "soft_freeze" })
	end
end

local function isResetChatMessage(text)
	if type(text) ~= "string" or text == "" then
		return false
	end
	local low = string.lower(text)
	if string.find(low, "reset vip server", 1, true) then
		return true
	end
	if string.find(low, "refresh vip server", 1, true) then
		return true
	end
	if string.find(low, "kicking everyone", 1, true) and string.find(low, "rejoin", 1, true) then
		return true
	end
	return false
end

local function onChatNotice(text, senderUserId)
	if senderUserId ~= nil and LP and senderUserId == LP.UserId then
		return
	end
	if isResetChatMessage(text) then
		lastResetNoticeAt = os.clock()
		log("Info", "Detected VIP reset notice in chat — Alt-Follow-Reset armed (" .. tostring(ALT_RESET_ARM_SEC) .. "s)")
	end
end

local function onErrorMessageChanged(err)
	if type(err) ~= "string" or err == "" then
		return
	end
	if Rejoin.GaveUp or Rejoin.IsRejoining then
		return
	end
	local m = mcfg()
	local errCode = readErrorCode()
	local now = os.clock()
	local isReset = pendingResetDisconnect and (now - pendingResetAt) < 30
	if isReset then
		pendingResetDisconnect = false
	end

	local low = string.lower(err)
	local isAltFollow = (m.altFollowReset == true) and not isReset and (
		(lastResetNoticeAt > 0 and (now - lastResetNoticeAt) <= ALT_RESET_ARM_SEC)
		or (errCode == 267 and string.find(low, "reset", 1, true) ~= nil)
	)

	-- Intentional manual disconnect by the player (not initiated by Lag.ResetServer)
	if err == "DisconnectClientRequest" and not isReset then
		return
	end

	-- Error 273: Same account launched from a different device
	local isSameAccount = (errCode == 273) or (string.find(low, "same account", 1, true) ~= nil)
	if isSameAccount and m.autoRejoinSkipSameAccount == true then
		log("Ban", "Error 273 (same account on another device) — pausing auto-rejoin to avoid kick loop")
		recordTelemetryEvent({
			kind = "disconnect",
			code = errCode > 0 and errCode or 273,
			reason = err,
		})
		Env.tSpawn(function()
			sendDisconnectWebhook(err, errCode > 0 and errCode or 273, false)
		end)
		return
	end

	if m.autoRejoin ~= true then
		recordTelemetryEvent({
			kind = "disconnect",
			code = errCode > 0 and errCode or nil,
			reason = err,
		})
		Env.tSpawn(function()
			sendDisconnectWebhook(err, errCode, false)
		end)
		return
	end

	Rejoin.TriggerRejoin(err, {
		code = errCode,
		isReset = isReset,
		isAltFollow = isAltFollow,
	})
end

function Rejoin.Init()
	if Rejoin.Initialized then
		return Rejoin
	end
	Rejoin.Initialized = true
	Rejoin.IsRejoining = false
	Rejoin.GaveUp = false
	teleportFailed = false

	local conns = G.State.conns
	if TeleportService and TeleportService.TeleportInitFailed then
		local okC, conn = pcall(function()
			return TeleportService.TeleportInitFailed:Connect(function(player)
				if player == LP then
					teleportFailed = true
				end
			end)
		end)
		if okC and conn then
			conns[#conns + 1] = conn
		end
	end

	if GuiService and GuiService.ErrorMessageChanged then
		local okG, conn = pcall(function()
			return GuiService.ErrorMessageChanged:Connect(onErrorMessageChanged)
		end)
		if okG and conn then
			conns[#conns + 1] = conn
		end
	end

	-- Passive Alt-Follow-Reset chat listeners (100% read-only)
	local tcs = safeGetService("TextChatService")
	if tcs and tcs.MessageReceived then
		local okT, conn = pcall(function()
			return tcs.MessageReceived:Connect(function(msg)
				if not msg then
					return
				end
				local uid = nil
				if msg.TextSource then
					uid = msg.TextSource.UserId
				end
				onChatNotice(msg.Text, uid)
			end)
		end)
		if okT and conn then
			conns[#conns + 1] = conn
		end
	end

	local defChat = RS and RS:FindFirstChild("DefaultChatSystemChatEvents")
	local onMsg = defChat and defChat:FindFirstChild("OnMessageDoneFiltering")
	if onMsg and onMsg.OnClientEvent then
		local okL, conn = pcall(function()
			return onMsg.OnClientEvent:Connect(function(data)
				if type(data) == "table" then
					onChatNotice(data.Message, data.SpeakerUserId)
				end
			end)
		end)
		if okL and conn then
			conns[#conns + 1] = conn
		end
	end

	return Rejoin
end

function Rejoin.GetStatusLabel()
	local m = mcfg()
	if Rejoin.IsRejoining then
		return "Rejoin: REJOINING..."
	end
	if m.autoRejoin ~= true then
		return "Rejoin: OFF"
	end
	local code = Rejoin.ParseLinkCode(m.privateServerLink or "")
	if code then
		return "Rejoin: VIP ON"
	end
	return "Rejoin: Same-Server ON"
end

G.Monitor.Rejoin = Rejoin
return Rejoin
