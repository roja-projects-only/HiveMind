-- init.lua — Entrypoint for HiveMind (_G.BlueHiveSync modular build + integrated VIP Server Monitor).
local G = _G.BlueHiveSync

-- Core
G.Require("core/state")
G.Require("core/json")
G.Require("core/config")

-- Readers
G.Require("readers/stats")
G.Require("readers/world")
G.Require("readers/buffs")
G.Require("readers/beequips")
G.Require("readers/perf")
G.Require("readers/events")
G.Require("readers/telemetry")

-- Network
G.Require("network/sync")

-- VIP Server Monitor (opt-in, paused by default)
local MonLogger = G.Require("monitor/logger")
local MonScanner = G.Require("monitor/scanner")
local MonChat = G.Require("monitor/chat")
local MonWebhook = G.Require("monitor/webhook")
local MonEngine = G.Require("monitor/engine")
local MonLag = G.Require("monitor/lag")
local MonAntiLag = G.Require("monitor/antilag")
local MonRejoin = G.Require("monitor/rejoin")

-- UI
G.Require("ui/theme")
local Win = G.Require("ui/window")
local Tabs = G.Require("ui/tabs")
local MonitorTab = G.Require("ui/monitor_tab")
local WebhooksTab = G.Require("ui/webhooks_tab")
local ConfigTab = G.Require("ui/config_tab")
local LogsTab = G.Require("ui/logs_tab")

MonEngine.Init()
MonRejoin.Init()
if G.Config.monitor.safeAntiLag == true then
	pcall(MonAntiLag.Apply, true)
end

local winObj = Win.create()
Tabs.build(winObj, MonitorTab.build, WebhooksTab.build, ConfigTab.build, LogsTab.build)

-- Idempotent teardown stored on _G.BlueHiveSync.Cleanup
local function cleanup()
	local ST = G.State
	if ST.cleaned then
		return
	end
	ST.cleaned = true
	ST.alive = false
	if G.Telemetry and type(G.Telemetry.saveBuf) == "function" then
		pcall(G.Telemetry.saveBuf)
	end
	if type(G.SaveRuntimeState) == "function" then
		pcall(G.SaveRuntimeState)
	end
	pcall(function()
		MonEngine.Stop(true)
	end)
	for i = 1, #ST.conns do
		pcall(function()
			ST.conns[i]:Disconnect()
		end)
	end
	G.Env.tClear(ST.conns)
	if G.UI.Screen then
		pcall(function()
			G.UI.Screen:Destroy()
		end)
	end
	_G.BSSMonitor = nil
end
G.Cleanup = cleanup

-- _G.BSSMonitor compatibility facade for existing console/script workflows
_G.BSSMonitor = {
	Config = G.Config.monitor,
	Scanner = MonScanner,
	Webhook = MonWebhook,
	Chat = MonChat,
	Monitor = MonEngine,
	MonitorState = G.Monitor.State,
	Logger = MonLogger,
	Lag = MonLag,
	AntiLag = MonAntiLag,
	Rejoin = MonRejoin,
	joinPrivateServer = function()
		return MonRejoin.JoinPrivateServer()
	end,
	rejoin = function()
		return MonRejoin.RejoinNow()
	end,
	setAntiLag = function(enabled)
		G.Config.monitor.safeAntiLag = (enabled == true)
		G.SaveConfig()
		return MonAntiLag.Apply(enabled == true)
	end,
	start = function()
		return MonEngine.Start()
	end,
	stop = function()
		return MonEngine.Stop(false)
	end,
	toggle = function()
		return MonEngine.Toggle()
	end,
	scan = function()
		if G.Monitor.State.IsRunning then
			return MonEngine.RunCycle()
		end
		return MonEngine.ScanOnly()
	end,
	status = function()
		return MonEngine.GetStatus()
	end,
	ban = function(name)
		return MonEngine.ManualBan(name)
	end,
	getLowestStats = function()
		return MonEngine.GetLowestStatsPlayer(true)
	end,
	kickLowest = function()
		return MonEngine.KickLowestStats()
	end,
	whitelist = function(name)
		local ok = G.AddToWhitelist(name)
		if G.UI.UpdateMonitor then
			pcall(G.UI.UpdateMonitor)
		end
		return ok
	end,
	unwhitelist = function(name)
		local ok = G.RemoveFromWhitelist(name)
		if G.UI.UpdateMonitor then
			pcall(G.UI.UpdateMonitor)
		end
		return ok
	end,
	showGui = function()
		if G.UI.Main then
			G.UI.Main.Visible = true
		end
	end,
	hideGui = function()
		if G.UI.Main then
			G.UI.Main.Visible = false
		end
	end,
	testChat = function()
		return MonChat.SendTestMessage()
	end,
	testWebhook = function()
		if not G.IsMonitorWebhookConfigured() then
			print("[HiveMind Monitor] Webhook not configured. Set Monitor Webhook URL in the Webhooks tab.")
			return false, "Not configured"
		end
		return MonWebhook.SendTestNotification()
	end,
	setLogLevel = function(level)
		MonLogger.SetLevel(level)
		if type(level) == "string" then
			G.Config.monitor.logLevel = string.upper(level)
			G.SaveConfig()
		end
	end,
	getLogs = function(count)
		return MonLogger.GetRecent(count or 20)
	end,
	clearLogs = function()
		MonLogger.Clear()
		if G.UI.UpdateLogs then
			pcall(G.UI.UpdateLogs)
		end
		if G.UI.UpdateMonitor then
			pcall(G.UI.UpdateMonitor)
		end
	end,
	lagStatus = function()
		return MonLag.GetSnapshot()
	end,
	testLagAlert = function()
		return MonLag.SendTestAlert()
	end,
	resetServer = function()
		return MonLag.ResetServer(true)
	end,
	kickAll = function()
		return MonLag.ResetServer(false)
	end,
	cleanup = cleanup,
	version = G.Const.VERSION,
}

-- Boot read-only telemetry, initial hive preview, and hourly auto-sync loop
local World = G.Readers.World
local Tele = G.Telemetry
local Net = G.Network
local Env = G.Env
local U = G.Util
local Const = G.Const
local ST = G.State
local cfg = G.Config
local Players = G.Services.Players
local LP = G.Account.LP

World.loadZones()

local function needsMonitorCountdown()
	local m = cfg.monitor
	local grace = m.gracePeriod or 20
	local totalTimeout = grace + (m.scanTimeout or 100)
	local now = os.clock()
	local monState = G.Monitor.State
	local list = Players:GetPlayers()
	for i = 1, #list do
		local p = list[i]
		if p ~= LP then
			local jt = monState.PlayerJoinTimes[p.Name]
			if jt then
				local elapsed = now - jt
				if elapsed < (grace + 2) then
					return true
				elseif elapsed < (totalTimeout + 2) and not monState.LastScanResults[p.Name] then
					return true
				end
			end
		end
	end
	return false
end

Env.tSpawn(function()
	if cfg._migratedLegacyMonitor and G.Notify then
		G.Notify("Monitor Migrated", "Imported settings from BSS-Monitor/config.json.", "info")
	end

	if G.Readers and G.Readers.Events and type(G.Readers.Events.init) == "function" then
		pcall(G.Readers.Events.init)
	end
	pcall(Tele.sampleBuff)
	pcall(Tele.sampleHoney)
	pcall(Tele.samplePerf)
	if G.UI.UpdateLabels then
		G.UI.UpdateLabels()
	end

	Env.tWait(1)
	if ST.alive then
		if ST.rejoinedFromHiveMind == true then
			pcall(MonRejoin.HandlePostRejoinBoot)
		end
		if cfg.monitor.autoStart == true and not G.Monitor.State.IsRunning then
			pcall(MonEngine.Start)
		elseif not G.Monitor.State.IsRunning then
			pcall(MonEngine.ScanOnly)
		end
	end

	if cfg.autoEnabled and U.trim(cfg.url) ~= "" and G.GetKey() ~= "" then
		local nowSec = os.time()
		if ST.resumedSession and ST.nextAt > nowSec then
			local resumeMsg = "Resumed · Next in " .. U.cd(ST.nextAt - nowSec)
			Net.setStatus(resumeMsg, G.Theme.C.Grn)
		elseif ST.resumedSession and ST.nextAt <= nowSec then
			local bufAge = G.Buffer and (nowSec - G.Buffer.windowStart) or 0
			local dueReason = (bufAge >= (Const.MIN_GRAPH_SEC or 2700)) and "auto" or "boot"
			Net.setStatus(dueReason == "auto" and "Overdue hourly graph in 6s..." or "Syncing hive snapshot in 6s...", G.Theme.C.Sky)
			Env.tWait(5)
			if ST.alive and cfg.autoEnabled then
				Net.doSync(dueReason)
			end
		else
			Net.setStatus("Initial snapshot sync in 6s...", G.Theme.C.Sky)
			Env.tWait(5)
			if ST.alive and cfg.autoEnabled then
				Net.doSync("boot")
			end
		end
	end

	local nextBuff = os.clock() + Const.BUFF_SEC
	local nextHoney = os.clock() + Const.HONEY_SEC
	local nextPerf = os.clock() + (Const.PERF_SEC or 30)
	local nextLag = os.clock() + 5
	local nextHeartbeat = os.clock() + 60

	pcall(G.SaveRuntimeState)
	pcall(MonLag.Tick)

	while ST.alive do
		Env.tWait(1)
		if not ST.alive then
			break
		end
		local c = os.clock()
		if c >= nextBuff then
			nextBuff = c + Const.BUFF_SEC
			pcall(Tele.sampleBuff)
		end
		if c >= nextHoney then
			nextHoney = c + Const.HONEY_SEC
			pcall(Tele.sampleHoney)
		end
		if c >= nextPerf then
			nextPerf = c + (Const.PERF_SEC or 30)
			pcall(Tele.samplePerf)
		end
		if c >= nextHeartbeat then
			nextHeartbeat = c + 60
			pcall(G.SaveRuntimeState)
		end
		local lagTicked = false
		if c >= nextLag then
			nextLag = c + 5
			pcall(MonLag.Tick)
			pcall(MonRejoin.TickWatchdog)
			lagTicked = true
		end
		if cfg.autoEnabled and not ST.sending and os.time() >= ST.nextAt then
			if U.trim(cfg.url) ~= "" and G.GetKey() ~= "" then
				Env.tSpawn(function()
					Net.doSync("auto")
				end)
			else
				ST.nextAt = os.time() + Const.SYNC_SEC
			end
		end
		if G.UI.UpdateLabels then
			G.UI.UpdateLabels()
		end
		if G.UI.UpdateMonitor and (lagTicked or needsMonitorCountdown()) then
			pcall(G.UI.UpdateMonitor)
		end
	end
end)

print("[HiveMind] Loaded v" .. G.Const.VERSION .. " for " .. LP.Name .. " (" .. G.Account.BADGE .. ", UserId " .. G.Account.UID .. ") via _G.BlueHiveSync & _G.BSSMonitor.")
