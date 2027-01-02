-- core/config.lua — Persistent per-account config stored in bss_sync_config.json.
local G = _G.BlueHiveSync
local U = G.Util
local Env = G.Env
local UID = G.Account.UID
local CFG_FILE = G.Const.CFG_FILE

local VALID_LOG_LEVELS = {
	DEBUG = true,
	INFO = true,
	WARN = true,
	ERROR = true,
	CRITICAL = true,
	NONE = true,
}

local function defaultMonitor()
	return {
		autoStart = false,
		dryRun = false,
		useKick = true,
		banOnRejoin = true,
		minimumLevel = 17,
		requiredPercent = 0.80,
		minBeesRequired = 45,
		maxPlayers = 6,
		checkInterval = 30,
		gracePeriod = 20,
		scanTimeout = 100,
		banCooldown = 5,
		whitelist = {},
		webhookEnabled = true,
		webhookUrl = "",
		discordUserId = "",
		iconBaseUrl = "",
		mobileRenotifyInterval = 300,
		mobileMode = "auto",
		logLevel = "WARN",
		lagDetectEnabled = false,
		lagPingThreshold = 500,
		lagFpsThreshold = 0,
		lagDuration = 20,
		lagCooldown = 600,
		autoResetOnLag = false,
		maxUptimeResetHours = 0,
		vipServerId = "",
		autoLeaveOnReset = true,
		announceResetInChat = true,
		autoRejoin = false,
		autoRejoinPublicFallback = false,
		privateServerLink = "",
		autoRejoinQueueLoader = true,
		autoRejoinSkipSameAccount = true,
		autoRejoinAfterReset = true,
		autoRejoinResetDelaySec = 15,
		autoRejoinNotifyWebhook = true,
		autoResumeMonitor = true,
		altFollowReset = true,
		altFollowResetDelaySec = 20,
		freezeWatchdogEnabled = false,
		freezeWatchdogSec = 90,
		safeAntiLag = false,
	}
end

local cfg = {
	url = G.Const.DEFAULT_URL,
	apiKey = "",
	keys = {},
	webhooks = {},
	autoEnabled = true,
	recordGraphs = true,
	sendDiscord = true,
	showMobileToggle = G.Env.isTouch,
	monitor = defaultMonitor(),
	_migratedLegacyMonitor = false,
}

local function clampInt(v, lo, hi, fallback)
	local n = tonumber(v)
	if not n or n ~= n then
		return fallback
	end
	return math.floor(Env.clamp(math.floor(n + 0.5), lo, hi))
end

local function normalizeWhitelist(list)
	local out = {}
	local seen = {}
	if type(list) == "table" then
		for i = 1, #list do
			local name = list[i]
			if type(name) == "string" then
				local trimmed = U.trim(name)
				local low = string.lower(trimmed)
				if trimmed ~= "" and not seen[low] then
					seen[low] = true
					out[#out + 1] = trimmed
				end
			end
		end
	end
	return out
end

local function pick(tbl, camelKey, upperKey)
	local v = tbl[camelKey]
	if v ~= nil then
		return v, true
	end
	if upperKey ~= nil and tbl[upperKey] ~= nil then
		return tbl[upperKey], true
	end
	return nil, false
end

function G.ApplyMonitorTable(tbl)
	if type(tbl) ~= "table" then
		return
	end
	local m = cfg.monitor

	local v, has = pick(tbl, "autoStart", "AUTO_START")
	if has and type(v) == "boolean" then
		m.autoStart = v
	end

	v, has = pick(tbl, "dryRun", "DRY_RUN")
	if has and type(v) == "boolean" then
		m.dryRun = v
	end

	v, has = pick(tbl, "useKick", "USE_KICK")
	if has and type(v) == "boolean" then
		m.useKick = v
	end

	v, has = pick(tbl, "banOnRejoin", "BAN_ON_REJOIN")
	if has and type(v) == "boolean" then
		m.banOnRejoin = v
	end

	v, has = pick(tbl, "webhookEnabled", "WEBHOOK_ENABLED")
	if has and type(v) == "boolean" then
		m.webhookEnabled = v
	end

	v, has = pick(tbl, "minimumLevel", "MINIMUM_LEVEL")
	if has then
		m.minimumLevel = clampInt(v, 1, 23, m.minimumLevel)
	end

	v, has = pick(tbl, "requiredPercent", "REQUIRED_PERCENT")
	if has then
		local n = tonumber(v)
		if n and n == n then
			if n > 1 and n <= 100 then
				n = n / 100
			end
			m.requiredPercent = Env.clamp(n, 0, 1)
		end
	end

	v, has = pick(tbl, "minBeesRequired", "MIN_BEES_REQUIRED")
	if has then
		m.minBeesRequired = clampInt(v, 1, 50, m.minBeesRequired)
	end

	v, has = pick(tbl, "maxPlayers", "MAX_PLAYERS")
	if has then
		m.maxPlayers = clampInt(v, 1, 6, m.maxPlayers)
	end

	v, has = pick(tbl, "checkInterval", "CHECK_INTERVAL")
	if has then
		m.checkInterval = clampInt(v, 1, 300, m.checkInterval)
	end

	v, has = pick(tbl, "gracePeriod", "GRACE_PERIOD")
	if has then
		m.gracePeriod = clampInt(v, 0, 120, m.gracePeriod)
	end

	v, has = pick(tbl, "scanTimeout", "SCAN_TIMEOUT")
	if has then
		m.scanTimeout = clampInt(v, 1, 300, m.scanTimeout)
	end

	v, has = pick(tbl, "banCooldown", "BAN_COOLDOWN")
	if has then
		m.banCooldown = clampInt(v, 1, 60, m.banCooldown)
	end

	v, has = pick(tbl, "mobileRenotifyInterval", "MOBILE_RENOTIFY_INTERVAL")
	if has then
		m.mobileRenotifyInterval = clampInt(v, 60, 3600, m.mobileRenotifyInterval)
	end

	v, has = pick(tbl, "whitelist", "WHITELIST")
	if has and type(v) == "table" then
		m.whitelist = normalizeWhitelist(v)
	end

	v, has = pick(tbl, "webhookUrl", "WEBHOOK_URL")
	if has and type(v) == "string" then
		m.webhookUrl = U.trim(v)
	end

	v, has = pick(tbl, "discordUserId", "DISCORD_USER_ID")
	if has and type(v) == "string" then
		m.discordUserId = U.trim(v)
	end

	v, has = pick(tbl, "iconBaseUrl", "ICON_BASE_URL")
	if has and type(v) == "string" then
		local cleanIconUrl = U.trim(v)
		if cleanIconUrl == "" or string.match(cleanIconUrl, "^https://") then
			m.iconBaseUrl = cleanIconUrl
		end
	end

	v, has = pick(tbl, "mobileMode", "MOBILE_MODE")
	if has then
		if v == true or v == "mobile" then
			m.mobileMode = "mobile"
		elseif v == false or v == "desktop" then
			m.mobileMode = "desktop"
		elseif v == "auto" then
			m.mobileMode = "auto"
		end
	end

	v, has = pick(tbl, "logLevel", "LOG_LEVEL")
	if has and type(v) == "string" then
		local up = string.upper(U.trim(v))
		if VALID_LOG_LEVELS[up] then
			m.logLevel = up
		end
	end

	v, has = pick(tbl, "lagDetectEnabled", "LAG_DETECT_ENABLED")
	if has and type(v) == "boolean" then
		m.lagDetectEnabled = v
	end

	v, has = pick(tbl, "lagPingThreshold", "LAG_PING_THRESHOLD")
	if has then
		m.lagPingThreshold = clampInt(v, 100, 5000, m.lagPingThreshold)
	end

	v, has = pick(tbl, "lagFpsThreshold", "LAG_FPS_THRESHOLD")
	if has then
		m.lagFpsThreshold = clampInt(v, 0, 55, m.lagFpsThreshold)
	end

	v, has = pick(tbl, "lagDuration", "LAG_DURATION")
	if has then
		m.lagDuration = clampInt(v, 5, 120, m.lagDuration)
	end

	v, has = pick(tbl, "lagCooldown", "LAG_COOLDOWN")
	if has then
		m.lagCooldown = clampInt(v, 60, 3600, m.lagCooldown)
	end

	v, has = pick(tbl, "autoResetOnLag", "AUTO_RESET_ON_LAG")
	if has and type(v) == "boolean" then
		m.autoResetOnLag = v
	end

	v, has = pick(tbl, "maxUptimeResetHours", "MAX_UPTIME_RESET_HOURS")
	if has then
		m.maxUptimeResetHours = clampInt(v, 0, 48, m.maxUptimeResetHours)
	end

	v, has = pick(tbl, "vipServerId", "VIP_SERVER_ID")
	if has and type(v) == "string" then
		local cleanId = U.trim(v)
		if cleanId == "" or string.match(cleanId, "^%d+$") then
			m.vipServerId = cleanId
		end
	end

	v, has = pick(tbl, "autoLeaveOnReset", "AUTO_LEAVE_ON_RESET")
	if has and type(v) == "boolean" then
		m.autoLeaveOnReset = v
	end

	v, has = pick(tbl, "announceResetInChat", "ANNOUNCE_RESET_IN_CHAT")
	if has and type(v) == "boolean" then
		m.announceResetInChat = v
	end

	v, has = pick(tbl, "autoRejoin", "AUTO_REJOIN")
	if has and type(v) == "boolean" then
		m.autoRejoin = v
	end

	v, has = pick(tbl, "autoRejoinPublicFallback", "AUTO_REJOIN_PUBLIC_FALLBACK")
	if has and type(v) == "boolean" then
		m.autoRejoinPublicFallback = v
	end

	v, has = pick(tbl, "privateServerLink", "PRIVATE_SERVER_LINK")
	if has and type(v) == "string" then
		m.privateServerLink = U.trim(v)
	end

	v, has = pick(tbl, "autoRejoinQueueLoader", "AUTO_REJOIN_QUEUE_LOADER")
	if has and type(v) == "boolean" then
		m.autoRejoinQueueLoader = v
	end

	v, has = pick(tbl, "autoRejoinSkipSameAccount", "AUTO_REJOIN_SKIP_SAME_ACCOUNT")
	if has and type(v) == "boolean" then
		m.autoRejoinSkipSameAccount = v
	end

	v, has = pick(tbl, "autoRejoinAfterReset", "AUTO_REJOIN_AFTER_RESET")
	if has and type(v) == "boolean" then
		m.autoRejoinAfterReset = v
	end

	v, has = pick(tbl, "autoRejoinResetDelaySec", "AUTO_REJOIN_RESET_DELAY_SEC")
	if has then
		m.autoRejoinResetDelaySec = clampInt(v, 5, 60, m.autoRejoinResetDelaySec)
	end

	v, has = pick(tbl, "autoRejoinNotifyWebhook", "AUTO_REJOIN_NOTIFY_WEBHOOK")
	if has and type(v) == "boolean" then
		m.autoRejoinNotifyWebhook = v
	end

	v, has = pick(tbl, "autoResumeMonitor", "AUTO_RESUME_MONITOR")
	if has and type(v) == "boolean" then
		m.autoResumeMonitor = v
	end

	v, has = pick(tbl, "altFollowReset", "ALT_FOLLOW_RESET")
	if has and type(v) == "boolean" then
		m.altFollowReset = v
	end

	v, has = pick(tbl, "altFollowResetDelaySec", "ALT_FOLLOW_RESET_DELAY_SEC")
	if has then
		m.altFollowResetDelaySec = clampInt(v, 5, 90, m.altFollowResetDelaySec)
	end

	v, has = pick(tbl, "freezeWatchdogEnabled", "FREEZE_WATCHDOG_ENABLED")
	if has and type(v) == "boolean" then
		m.freezeWatchdogEnabled = v
	end

	v, has = pick(tbl, "freezeWatchdogSec", "FREEZE_WATCHDOG_SEC")
	if has then
		m.freezeWatchdogSec = clampInt(v, 30, 300, m.freezeWatchdogSec)
	end

	v, has = pick(tbl, "safeAntiLag", "SAFE_ANTI_LAG")
	if has and type(v) == "boolean" then
		m.safeAntiLag = v
	end
end

-- Precedence:
-- 1) defaults
-- 2) _G.BSSMonitorConfig overrides
-- 3) saved bss_sync_config.json (persisted UI edits take precedence)
-- 4) one-time auto-migration from BSS-Monitor/config.json if no saved monitor block exists
local explicitAutoStart = false
if type(_G.BSSMonitorConfig) == "table" then
	if _G.BSSMonitorConfig.AUTO_START == true or _G.BSSMonitorConfig.autoStart == true then
		explicitAutoStart = true
	end
	G.ApplyMonitorTable(_G.BSSMonitorConfig)
end

local saved = U.readJson(CFG_FILE)
local keyDirty = false
if saved then
	if type(saved.url) == "string" and U.trim(saved.url) ~= "" then
		cfg.url = U.trim(saved.url)
	end
	if type(saved.apiKey) == "string" then
		cfg.apiKey = U.trim(saved.apiKey)
	end
	if type(saved.keys) == "table" then
		cfg.keys = saved.keys
	end
	if type(saved.webhooks) == "table" then
		cfg.webhooks = saved.webhooks
	end
	local boolKeys = { "autoEnabled", "recordGraphs", "sendDiscord", "showMobileToggle" }
	for i = 1, #boolKeys do
		local k = boolKeys[i]
		if type(saved[k]) == "boolean" then
			cfg[k] = saved[k]
		end
	end
end

if U.trim(cfg.url) == "" then
	cfg.url = G.Const.DEFAULT_URL
end

-- Apply personalized 1-line loader overrides (_G.HiveMindKey / _G.HiveMindUrl)
if type(_G.HiveMindKey) == "string" then
	local injectedKey = U.trim(_G.HiveMindKey)
	if injectedKey ~= "" and injectedKey ~= cfg.apiKey then
		cfg.apiKey = injectedKey
		keyDirty = true
	end
end
if type(_G.HiveMindUrl) == "string" then
	local injectedUrl = U.trim(_G.HiveMindUrl)
	if injectedUrl ~= "" and injectedUrl ~= cfg.url then
		cfg.url = injectedUrl
		keyDirty = true
	end
end

G.Config = cfg

function G.SaveConfig()
	local m = cfg.monitor
	return U.writeJson(CFG_FILE, {
		url = U.trim(cfg.url),
		apiKey = U.trim(cfg.apiKey),
		keys = cfg.keys,
		webhooks = cfg.webhooks,
		autoEnabled = cfg.autoEnabled == true,
		recordGraphs = cfg.recordGraphs == true,
		sendDiscord = cfg.sendDiscord == true,
		showMobileToggle = cfg.showMobileToggle == true,
		monitor = {
			autoStart = m.autoStart == true,
			dryRun = m.dryRun == true,
			useKick = m.useKick == true,
			banOnRejoin = m.banOnRejoin == true,
			minimumLevel = m.minimumLevel,
			requiredPercent = m.requiredPercent,
			minBeesRequired = m.minBeesRequired,
			maxPlayers = m.maxPlayers,
			checkInterval = m.checkInterval,
			gracePeriod = m.gracePeriod,
			scanTimeout = m.scanTimeout,
			banCooldown = m.banCooldown,
			whitelist = U.arr(m.whitelist),
			webhookEnabled = m.webhookEnabled == true,
			webhookUrl = U.trim(m.webhookUrl),
			discordUserId = U.trim(m.discordUserId),
			iconBaseUrl = U.trim(m.iconBaseUrl or ""),
			mobileRenotifyInterval = m.mobileRenotifyInterval,
			mobileMode = m.mobileMode,
			logLevel = m.logLevel,
			lagDetectEnabled = m.lagDetectEnabled == true,
			lagPingThreshold = m.lagPingThreshold,
			lagFpsThreshold = m.lagFpsThreshold,
			lagDuration = m.lagDuration,
			lagCooldown = m.lagCooldown,
			autoResetOnLag = m.autoResetOnLag == true,
			maxUptimeResetHours = m.maxUptimeResetHours,
			vipServerId = U.trim(m.vipServerId or ""),
			autoLeaveOnReset = m.autoLeaveOnReset == true,
			announceResetInChat = m.announceResetInChat == true,
			autoRejoin = m.autoRejoin == true,
			autoRejoinPublicFallback = m.autoRejoinPublicFallback == true,
			privateServerLink = U.trim(m.privateServerLink or ""),
			autoRejoinQueueLoader = m.autoRejoinQueueLoader == true,
			autoRejoinSkipSameAccount = m.autoRejoinSkipSameAccount == true,
			autoRejoinAfterReset = m.autoRejoinAfterReset == true,
			autoRejoinResetDelaySec = m.autoRejoinResetDelaySec,
			autoRejoinNotifyWebhook = m.autoRejoinNotifyWebhook == true,
			autoResumeMonitor = m.autoResumeMonitor == true,
			altFollowReset = m.altFollowReset == true,
			altFollowResetDelaySec = m.altFollowResetDelaySec,
			freezeWatchdogEnabled = m.freezeWatchdogEnabled == true,
			freezeWatchdogSec = m.freezeWatchdogSec,
			safeAntiLag = m.safeAntiLag == true,
		},
	})
end

if keyDirty then
	G.SaveConfig()
end

-- Runtime state persistence (retains nextAt across re-executions; resets after 30m inactivity)
function G.SaveRuntimeState()
	local ST = G.State
	if not ST then
		return false
	end
	local monActive = (G.Monitor and G.Monitor.State and G.Monitor.State.IsRunning == true) or (ST.wasMonitorRunning == true)
	return U.writeJson(G.Const.STATE_FILE, {
		anchorAt = tonumber(ST.anchorAt) or os.time(),
		nextAt = tonumber(ST.nextAt) or (os.time() + G.Const.SYNC_SEC),
		lastActiveAt = os.time(),
		lastSentAt = tonumber(ST.lastSentAt) or 0,
		lastSnapAt = tonumber(ST.lastSnapAt) or 0,
		lastSnapSig = type(ST.lastSnapSig) == "string" and ST.lastSnapSig or "",
		failStreak = tonumber(ST.failStreak) or 0,
		lastJobId = tostring(game.JobId or ""),
		wasMonitorRunning = monActive,
		rejoinStartedAt = tonumber(ST.rejoinStartedAt) or 0,
		rejoinTarget = type(ST.rejoinTarget) == "string" and ST.rejoinTarget or "",
	})
end

local function loadRuntimeState()
	local ST = G.State
	local now = os.time()
	local savedSt = U.readJson(G.Const.STATE_FILE)
	if not savedSt or type(savedSt.lastActiveAt) ~= "number" then
		ST.resumedSession = false
		return
	end
	local gap = now - savedSt.lastActiveAt
	if gap >= -60 and gap <= G.Const.INACTIVITY_RESET_SEC then
		ST.resumedSession = true
		local restoredNext = tonumber(savedSt.nextAt) or (now + G.Const.SYNC_SEC)
		if restoredNext > now + G.Const.SYNC_SEC then
			restoredNext = now + G.Const.SYNC_SEC
		end
		ST.nextAt = restoredNext
		ST.anchorAt = tonumber(savedSt.anchorAt) or (restoredNext - G.Const.SYNC_SEC)
		ST.lastSentAt = tonumber(savedSt.lastSentAt) or 0
		if ST.lastSentAt > 0 then
			ST.lastSent = os.date("%H:%M", ST.lastSentAt)
		end
		ST.lastSnapAt = tonumber(savedSt.lastSnapAt) or 0
		ST.lastSnapSig = type(savedSt.lastSnapSig) == "string" and savedSt.lastSnapSig or ""
		ST.failStreak = tonumber(savedSt.failStreak) or 0
		local prevJob = type(savedSt.lastJobId) == "string" and savedSt.lastJobId or ""
		local curJob = tostring(game.JobId or "")
		if prevJob ~= "" and curJob ~= "" and prevJob ~= curJob then
			ST.rejoinedServer = true
		end
		local rjAt = tonumber(savedSt.rejoinStartedAt) or 0
		if rjAt > 0 and (now - rjAt) >= -30 and (now - rjAt) <= 600 then
			ST.rejoinedFromHiveMind = true
			ST.rejoinDowntimeSec = math.max(1, now - rjAt)
			ST.wasMonitorRunning = (savedSt.wasMonitorRunning == true)
			ST.rejoinTarget = type(savedSt.rejoinTarget) == "string" and savedSt.rejoinTarget or ""
			ST.rejoinStartedAt = 0
		end
	else
		ST.resumedSession = false
		ST.anchorAt = now
		ST.nextAt = now + G.Const.SYNC_SEC
		ST.lastSentAt = 0
		ST.lastSnapAt = 0
		ST.lastSnapSig = ""
		ST.failStreak = 0
	end
end

loadRuntimeState()

if saved and type(saved.monitor) == "table" then
	G.ApplyMonitorTable(saved.monitor)
else
	local legacy = U.readJson(G.Const.LEGACY_MONITOR_CFG)
	if type(legacy) == "table" then
		G.ApplyMonitorTable(legacy)
		if not explicitAutoStart then
			cfg.monitor.autoStart = false
		end
		cfg._migratedLegacyMonitor = true
		G.SaveConfig()
	end
end

function G.GetKey()
	local shared = U.trim(cfg.apiKey or "")
	if shared ~= "" then
		return shared
	end
	return U.trim((cfg.keys and cfg.keys[UID]) or "")
end

function G.GetWebhook()
	return U.trim((cfg.webhooks and cfg.webhooks[UID]) or "")
end

function G.IsWhitelisted(username)
	if type(username) ~= "string" then
		return false
	end
	local low = string.lower(U.trim(username))
	if low == "" then
		return false
	end
	local wl = cfg.monitor.whitelist or {}
	for i = 1, #wl do
		if string.lower(wl[i]) == low then
			return true
		end
	end
	return false
end

function G.AddToWhitelist(username)
	local trimmed = U.trim(username)
	if trimmed == "" or G.IsWhitelisted(trimmed) then
		return false
	end
	local wl = cfg.monitor.whitelist
	wl[#wl + 1] = trimmed
	G.SaveConfig()
	return true
end

function G.RemoveFromWhitelist(username)
	local low = string.lower(U.trim(username))
	if low == "" then
		return false
	end
	local wl = cfg.monitor.whitelist
	for i = 1, #wl do
		if string.lower(wl[i]) == low then
			table.remove(wl, i)
			G.SaveConfig()
			return true
		end
	end
	return false
end

function G.IsMonitorWebhookConfigured()
	local m = cfg.monitor
	if m.webhookEnabled ~= true then
		return false
	end
	return U.trim(m.webhookUrl) ~= ""
end

return cfg
