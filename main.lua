-- HiveMind — BSS Sync, StatMonitor Recorder & VIP Server Monitor (auto-built from src/)
-- Loader: loadstring(game:HttpGet("https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/main.lua"))()
-- Universal Lua 5.1 / Delta / Roblox · Shared state in _G.BlueHiveSync

if _G.BlueHiveSync and type(_G.BlueHiveSync.Cleanup) == "function" then
	pcall(_G.BlueHiveSync.Cleanup)
end
if _G.__BssHiveSyncCleanup then
	pcall(_G.__BssHiveSyncCleanup)
	_G.__BssHiveSyncCleanup = nil
end
if _G.BSSMonitor and type(_G.BSSMonitor.cleanup) == "function" then
	pcall(_G.BSSMonitor.cleanup)
end

_G.BlueHiveSync = { _mods = {}, _cache = {} }
function _G.BlueHiveSync.Require(name)
	local G = _G.BlueHiveSync
	if G._cache[name] ~= nil then
		return G._cache[name]
	end
	local fn = G._mods[name]
	if type(fn) ~= "function" then
		error("[HiveMind] Missing module: " .. tostring(name))
	end
	local res = fn()
	if res == nil then
		res = true
	end
	G._cache[name] = res
	return res
end

-- >>> module: core/state.lua
_G.BlueHiveSync._mods["core/state"] = function()
	-- core/state.lua — Shared _G.BlueHiveSync state, services, executor shims, and BSS constants.
	local G = _G.BlueHiveSync

	local Players = game:GetService("Players")
	local RS = game:GetService("ReplicatedStorage")
	local Http = game:GetService("HttpService")
	local TS = game:GetService("TweenService")
	local UIS = game:GetService("UserInputService")
	local GuiService = game:GetService("GuiService")
	local TextService = game:GetService("TextService")
	local CoreGui = game:GetService("CoreGui")
	local RunService = game:GetService("RunService")
	local Lighting = game:GetService("Lighting")

	local LP = Players.LocalPlayer
	local UID = tostring(LP.UserId)
	local BADGE = "HiveMind"

	local httpReq = request
		or http_request
		or (http and http.request)
		or (syn and syn.request)
		or (fluxus and fluxus.request)

	local getUpval = (debug and debug.getupvalue) or getupvalue

	local function fallbackClamp(v, lo, hi)
		if v < lo then
			return lo
		end
		if v > hi then
			return hi
		end
		return v
	end

	local function fallbackClear(t)
		for k in pairs(t) do
			t[k] = nil
		end
	end

	local function fallbackWait(s)
		return wait(s or 0)
	end

	local function fallbackSpawn(fn, ...)
		local args = { ... }
		local co = coroutine.create(function()
			fn(unpack(args))
		end)
		local ok, err = coroutine.resume(co)
		if not ok then
			warn("[Blue Hive Sync] spawn error: " .. tostring(err))
		end
	end

	local function fallbackDelay(sec, fn)
		if type(delay) == "function" then
			delay(sec, fn)
		else
			fallbackSpawn(function()
				fallbackWait(sec)
				fn()
			end)
		end
	end

	G.Services = {
		Players = Players,
		RS = RS,
		Http = Http,
		TS = TS,
		UIS = UIS,
		GuiService = GuiService,
		TextService = TextService,
		CoreGui = CoreGui,
		RunService = RunService,
		Lighting = Lighting,
	}

	G.Env = {
		httpReq = httpReq,
		getUpval = getUpval,
		clamp = math.clamp or fallbackClamp,
		tClear = (table and table.clear) or fallbackClear,
		tWait = (task and task.wait) or fallbackWait,
		tSpawn = (task and task.spawn) or fallbackSpawn,
		tDelay = (task and task.delay) or fallbackDelay,
		isTouch = UIS.TouchEnabled and not UIS.KeyboardEnabled,
	}

	G.Account = {
		LP = LP,
		UID = UID,
		BADGE = BADGE,
	}

	G.Const = {
		VERSION = "2.4.0",
		TELEMETRY_VERSION = "2.0",
		DEFAULT_URL = "https://private-bss.vercel.app/api/ingest",
		LOADER_URL = "https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/main.lua",
		ICON_BASE_URL = "https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/assets/icons",
		ICON_VERSION = "1",
		CFG_FILE = "bss_sync_config.json",
		STATE_FILE = "bss_sync_state_" .. UID .. ".json",
		LEGACY_MONITOR_CFG = "BSS-Monitor/config.json",
		BUF_FILE = "bss_telemetry_buf_" .. UID .. ".json",
		SYNC_SEC = 3600,
		MIN_GRAPH_SEC = 2700,
		SNAP_SEC = 14400,
		INACTIVITY_RESET_SEC = 1800,
		MAX_BUFFER_AGE_SEC = 7200,
		BUFF_SEC = 6,
		HONEY_SEC = 60,
		PERF_SEC = 30,
	}

	G.State = {
		alive = true,
		conns = {},
		sending = false,
		testing = false,
		anchorAt = os.time(),
		nextAt = os.time() + G.Const.SYNC_SEC,
		lastSent = "Never",
		lastSentAt = 0,
		lastSnapAt = 0,
		lastSnapSig = "",
		failStreak = 0,
		resumedSession = false,
		rejoinedServer = false,
		rejoinStartedAt = 0,
		rejoinTarget = "",
		wasMonitorRunning = false,
		rejoinedFromHiveMind = false,
		rejoinDowntimeSec = 0,
		cleaned = false,
	}

	G.Live = {
		state = 0,
		field = "—",
		bag = 0,
		blessing = 0,
		bloat = 0,
		tide = 0,
		estHph = 0,
		n = { com = 0, mot = 0, sat = 0, ref = 0, inv = 0 },
	}

	G.UI = {}
	G.Monitor = {}

	G.Data = {
		combo = {
			haste = "Haste",
			redboost = "Red Boost",
			blueboost = "Blue Boost",
			whiteboost = "White Boost",
			focus = "Focus",
			bombcombo = "Bomb Combo",
			balloonaura = "Balloon Aura",
			clock = "Wealth Clock",
			inspire = "Inspire",
			pollenmark = "Pollen Mark",
			honeymark = "Honey Mark",
			reindeerfetch = "Reindeer Guidance",
			blessing = "Balloon Blessing",
			mondo = "Mondo Chick Blessing",
		},
		bool = {
			melody = "Melody",
			jbshare = "Jelly Bean Sharing Bonus",
			babylove = "Baby Love",
			festivemark = "Festive Mark",
			popstar = "Pop Star Aura",
		},
		bears = {
			"Brown Bear Morph",
			"Black Bear Morph",
			"Polar Bear Morph",
			"Panda Bear Morph",
			"Gummy Bear Morph",
			"Mother Bear Morph",
			"Science Bear Morph",
		},
		nectars = {
			comforting = "Comforting Nectar",
			motivating = "Motivating Nectar",
			satisfying = "Satisfying Nectar",
			refreshing = "Refreshing Nectar",
			invigorating = "Invigorating Nectar",
		},
		nFields = {
			Comforting = { "Dandelion Field", "Bamboo Field", "Pine Tree Forest" },
			Motivating = { "Mushroom Field", "Spider Field", "Strawberry Field", "Rose Field", "Stump Field" },
			Satisfying = { "Sunflower Field", "Pineapple Patch", "Pumpkin Patch" },
			Refreshing = { "Blue Flower Field", "Strawberry Field", "Coconut Field" },
			Invigorating = { "Clover Field", "Cactus Field", "Mountain Top Field", "Pepper Patch" },
		},
		boss = {
			["King Beetle"] = true,
			["Tunnel Bear"] = true,
			["Coconut Crab"] = true,
			["Stump Snail"] = true,
			["Mondo Chick"] = true,
			["Stick Bug"] = true,
			["Commando Chick"] = true,
		},
		vic = {
			["Vicious Bee"] = true,
			["Gifted Vicious Bee"] = true,
		},
		tokenIcons = {
			["1442863423"] = "Blue Boost",
			["1442859163"] = "Red Boost",
			["1629649299"] = "Focus",
			["65867881"] = "Haste",
			["253828517"] = "Melody",
			["1472256444"] = "Baby Love",
			["1629547638"] = "Token Link",
			["8083436978"] = "Inflate Balloons",
			["8083943936"] = "Surprise Party",
			["4528414666"] = "Summon Frog",
			["4889322534"] = "Fuzz Bombs",
			["4889470194"] = "Pollen Haze",
			["2000457501"] = "Inspire",
			["2499514197"] = "Honey Mark",
			["2499540966"] = "Pollen Mark",
			["6077288982"] = "Festive Mark",
			["1104415222"] = "Scratch",
			["4528379338"] = "Mark Surge",
		},
		rangeBuffs = {
			"blessing",
			"bloat",
			"tideblessing",
			"clock",
			"mondo",
			"comforting",
			"motivating",
			"satisfying",
			"refreshing",
			"invigorating",
		},
		zones = {},
	}

	return G
end

-- >>> module: core/json.lua
_G.BlueHiveSync._mods["core/json"] = function()
	-- core/json.lua — Formatting helpers & Roblox-safe JSON encoder/decoder on _G.BlueHiveSync.Util.
	local G = _G.BlueHiveSync
	local Http = G.Services.Http

	local U = {}

	function U.num(v)
		if type(v) ~= "number" then
			return tostring(v)
		end
		if v ~= v then
			return "NaN"
		end
		if v == math.huge then
			return "inf"
		end
		if v == -math.huge then
			return "-inf"
		end
		if v == math.floor(v) and math.abs(v) < 1e16 then
			return string.format("%d", v)
		end
		return string.format("%.10g", v)
	end

	function U.short(n)
		n = tonumber(n) or 0
		local a = math.abs(n)
		if a >= 1e15 then
			return string.format("%.2fQa", n / 1e15)
		end
		if a >= 1e12 then
			return string.format("%.2fT", n / 1e12)
		end
		if a >= 1e9 then
			return string.format("%.2fB", n / 1e9)
		end
		if a >= 1e6 then
			return string.format("%.2fM", n / 1e6)
		end
		if a >= 1e3 then
			return string.format("%.1fK", n / 1e3)
		end
		return string.format("%d", math.floor(n + 0.5))
	end

	function U.cd(sec)
		sec = math.max(0, math.floor(sec or 0))
		local h = math.floor(sec / 3600)
		local m = math.floor((sec % 3600) / 60)
		local s = sec % 60
		return string.format("%02d:%02d:%02d", h, m, s)
	end

	function U.trim(s)
		return tostring(s or ""):match("^%s*(.-)%s*$") or ""
	end

	function U.r2(v)
		return math.floor((tonumber(v) or 0) * 100 + 0.5) / 100
	end

	function U.mask(s)
		s = U.trim(s)
		if s == "" then
			return ""
		end
		if #s <= 8 then
			return string.rep("*", #s)
		end
		return "..." .. string.sub(s, -8)
	end

	function U.exec()
		if type(identifyexecutor) == "function" then
			local ok, n = pcall(identifyexecutor)
			if ok and n then
				return tostring(n)
			end
		end
		return "Roblox"
	end

	function U.srvNow()
		local ok, n = pcall(function()
			return workspace:GetServerTimeNow()
		end)
		if ok and type(n) == "number" then
			return n
		end
		return os.time()
	end

	function U.esc(s)
		return (s:gsub('[%z\1-\31\\"]', function(c)
			if c == '"' then
				return '\\"'
			elseif c == "\\" then
				return "\\\\"
			elseif c == "\n" then
				return "\\n"
			elseif c == "\r" then
				return "\\r"
			elseif c == "\t" then
				return "\\t"
			end
			return string.format("\\u%04x", string.byte(c))
		end))
	end

	local ARR_MT = {}

	function U.arr(t)
		local out = {}
		if type(t) == "table" then
			for i = 1, #t do
				out[i] = t[i]
			end
		end
		return setmetatable(out, ARR_MT)
	end

	function U.isArr(t)
		if getmetatable(t) == ARR_MT then
			return true
		end
		local n = 0
		local m = 0
		for k in pairs(t) do
			if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
				return false
			end
			if k > m then
				m = k
			end
			n = n + 1
		end
		if n == 0 or n ~= m then
			return false
		end
		for i = 1, m do
			if t[i] == nil then
				return false
			end
		end
		return true
	end

	function U.enc(v, dp, seen)
		dp = dp or 0
		seen = seen or {}
		if v == nil then
			return "null"
		end
		local t = typeof(v)
		if t == "boolean" then
			return tostring(v)
		end
		if t == "number" then
			if v ~= v or v == math.huge or v == -math.huge then
				return '"' .. tostring(v) .. '"'
			end
			return U.num(v)
		end
		if t == "string" then
			return '"' .. U.esc(v) .. '"'
		end
		if t == "Instance" then
			return '"' .. U.esc(v:GetFullName()) .. '"'
		end
		if t ~= "table" then
			return '"' .. U.esc(tostring(v)) .. '"'
		end
		if seen[v] then
			return '"<cycle>"'
		end
		if dp > 14 then
			return '"<max depth>"'
		end
		seen[v] = true
		local out
		if U.isArr(v) then
			local p = {}
			for i = 1, #v do
				p[i] = U.enc(v[i], dp + 1, seen)
			end
			out = "[" .. table.concat(p, ",") .. "]"
		else
			local ks = {}
			local p = {}
			for k in pairs(v) do
				ks[#ks + 1] = k
			end
			table.sort(ks, function(a, b)
				return tostring(a) < tostring(b)
			end)
			for i = 1, #ks do
				local k = ks[i]
				p[i] = '"' .. U.esc(tostring(k)) .. '":' .. U.enc(v[k], dp + 1, seen)
			end
			out = "{" .. table.concat(p, ",") .. "}"
		end
		seen[v] = nil
		return out
	end

	function U.dec(b)
		if type(b) ~= "string" or b == "" then
			return nil
		end
		local ok, d = pcall(function()
			return Http:JSONDecode(b)
		end)
		if ok and type(d) == "table" then
			return d
		end
		return nil
	end

	function U.readJson(p)
		if type(readfile) ~= "function" or type(isfile) ~= "function" then
			return nil
		end
		local okE, ex = pcall(isfile, p)
		if not (okE and ex) then
			return nil
		end
		local okR, raw = pcall(readfile, p)
		if okR and type(raw) == "string" then
			return U.dec(raw)
		end
		return nil
	end

	function U.writeJson(p, data)
		if type(writefile) ~= "function" then
			return false
		end
		local ok = pcall(writefile, p, U.enc(data))
		return ok
	end

	G.Util = U
	return U
end

-- >>> module: core/config.lua
_G.BlueHiveSync._mods["core/config"] = function()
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
end

-- >>> module: readers/stats.lua
_G.BlueHiveSync._mods["readers/stats"] = function()
	-- readers/stats.lua — Read-only ClientStatCache, CoreStats backpack %, and Totals deltas.
	local G = _G.BlueHiveSync
	local RS = G.Services.RS
	local LP = G.Account.LP
	local D = G.Data
	local Env = G.Env

	local R = {}

	function R.req(...)
		local n = RS
		local args = { ... }
		for i = 1, #args do
			if not n then
				return nil
			end
			local child = args[i]
			n = n:FindFirstChild(child)
		end
		if not n then
			return nil
		end
		local ok, mod = pcall(require, n)
		if ok then
			return mod
		end
		return nil
	end

	G.Mods = G.Mods or {}
	G.Mods.CSC = R.req("ClientStatCache")
	G.Mods.BuffTile = R.req("Gui", "TileDisplay", "BuffTile")
	G.Mods.Planters = R.req("LocalPlanters")

	function R.readCache()
		local csc = G.Mods.CSC
		if not csc or type(csc.Get) ~= "function" or type(Env.getUpval) ~= "function" then
			return nil
		end
		local ok, a, b = pcall(Env.getUpval, csc.Get, 1)
		if not ok then
			return nil
		end
		local up = (type(a) == "table") and a or b
		if type(up) == "table" then
			return up
		end
		return nil
	end

	function R.getStats(waitSec)
		local s = R.readCache()
		if s then
			return s
		end
		if not G.Mods.CSC then
			G.Mods.CSC = R.req("ClientStatCache")
		end
		if G.Mods.CSC and type(G.Mods.CSC.Get) == "function" then
			local ok, r = pcall(function()
				return G.Mods.CSC:Get()
			end)
			if ok and type(r) == "table" then
				return r
			end
		end
		local dl = os.clock() + (waitSec or 15)
		while os.clock() < dl do
			Env.tWait(0.25)
			s = R.readCache()
			if s then
				return s
			end
		end
		return nil
	end

	function R.bagPct()
		local core = LP:FindFirstChild("CoreStats")
		if not core then
			return nil
		end
		local p = core:FindFirstChild("Pollen")
		local m = core:FindFirstChild("Capacity")
		local pv = (p and tonumber(p.Value)) or 0
		local mv = (m and tonumber(m.Value)) or 0
		if mv <= 0 then
			return nil
		end
		return Env.clamp(math.floor((pv / mv) * 100 + 0.5), 0, 100)
	end

	function R.totals(st)
		local o = {
			bossKills = 0,
			vicKills = 0,
			bugKills = 0,
			planters = 0,
			questsDone = 0,
			balloonsCreated = 0,
		}
		if type(st) ~= "table" then
			return o
		end
		local tot = st.Totals
		if type(tot) == "table" then
			if type(tot.Kills) == "table" then
				for mob, n in pairs(tot.Kills) do
					local v = tonumber(n) or 0
					if D.boss[mob] then
						o.bossKills = o.bossKills + v
					elseif D.vic[mob] then
						o.vicKills = o.vicKills + v
					else
						o.bugKills = o.bugKills + v
					end
				end
			end
			o.planters = tonumber(tot.PlanterDataCreated) or 0
			o.balloonsCreated = tonumber(tot.BalloonsCreated) or 0
		end
		if type(st.Quests) == "table" and type(st.Quests.Completed) == "table" then
			o.questsDone = #st.Quests.Completed
		end
		return o
	end

	function R.cloneNumericMap(tbl)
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

	function R.diffNumericMaps(a, b, maxKeys)
		local out = {}
		if type(b) ~= "table" then
			return out
		end
		local items = {}
		for k, vb in pairs(b) do
			local va = (type(a) == "table" and tonumber(a[k])) or 0
			local d = vb - va
			if d > 0 then
				items[#items + 1] = { k = k, d = d }
			end
		end
		if maxKeys and #items > maxKeys then
			table.sort(items, function(x, y)
				return x.d > y.d
			end)
			for i = 1, maxKeys do
				out[items[i].k] = items[i].d
			end
		else
			for i = 1, #items do
				out[items[i].k] = items[i].d
			end
		end
		return out
	end

	function R.balloon(st)
		if type(st) ~= "table" or type(st.HiveBalloon) ~= "table" then
			return nil
		end
		local hb = st.HiveBalloon
		return {
			pollen = tonumber(hb.Pollen) or 0,
			pollenReached = tonumber(hb.PollenReached) or 0,
			lastDecay = tonumber(hb.LastDecayUpdate) or 0,
		}
	end

	function R.pollenSnap(st)
		local out = {
			all = 0,
			converted = 0,
			convertedAtHive = 0,
			colors = {},
			zones = {},
			byTag = {},
		}
		if type(st) ~= "table" or type(st.Totals) ~= "table" or type(st.Totals.Pollen) ~= "table" then
			return out
		end
		local p = st.Totals.Pollen
		out.all = tonumber(p.All) or 0
		out.converted = tonumber(p.Converted) or 0
		out.convertedAtHive = tonumber(p.ConvertedAtHive) or 0
		out.colors = R.cloneNumericMap(p.Colors)
		out.zones = R.cloneNumericMap(p.Zones)
		out.byTag = R.cloneNumericMap(p.ByTag)
		return out
	end

	function R.collectiblesSnap(st)
		if type(st) ~= "table" or type(st.Totals) ~= "table" then
			return {}
		end
		return R.cloneNumericMap(st.Totals.Collectibles)
	end

	function R.happeningsSnap(st)
		if type(st) ~= "table" or type(st.Totals) ~= "table" then
			return {}
		end
		return R.cloneNumericMap(st.Totals.Happenings)
	end

	function R.farmingScalars(st)
		local out = {
			conversionLinks = 0,
			starsCaught = 0,
			coconutsCaught = 0,
			coconutsSpawned = 0,
			numHoneyToggles = 0,
			flowersPollinated = 0,
			honeyFromPetals = 0,
			bloomsDefeated = 0,
			farmedHoney = 0,
		}
		if type(st) ~= "table" or type(st.Totals) ~= "table" then
			return out
		end
		local tot = st.Totals
		out.conversionLinks = tonumber(tot["Conversion Links"]) or 0
		out.starsCaught = tonumber(tot.StarsCaught) or 0
		out.coconutsCaught = tonumber(tot.CoconutsCaught) or 0
		out.coconutsSpawned = tonumber(tot.CoconutsSpawned) or 0
		out.numHoneyToggles = tonumber(tot.NumHoneyToggles) or 0
		out.flowersPollinated = tonumber(tot.FlowersPollinated) or 0
		out.honeyFromPetals = tonumber(tot.HoneyFromPetals) or 0
		out.farmedHoney = tonumber(tot.FarmedHoney) or 0
		if type(tot.Blooms) == "table" and type(tot.Blooms.Defeated) == "table" then
			out.bloomsDefeated = tonumber(tot.Blooms.Defeated.Any) or 0
		end
		return out
	end

	function R.abilitiesSnap(st)
		local out = {}
		if type(st) ~= "table" or type(st.Abilities) ~= "table" then
			return out
		end
		for k, ab in pairs(st.Abilities) do
			if type(ab) == "table" and type(ab.TriggerValues) == "table" then
				out[tostring(k)] = tonumber(ab.TriggerValues[1]) or 0
			end
		end
		return out
	end

	function R.hiveMeta(st)
		if type(st) ~= "table" then
			return nil
		end
		local beeCount = 0
		local giftedCount = 0
		local levelSum = 0
		local hc = st.Honeycomb
		if type(hc) == "table" then
			for x = 1, 5 do
				local col = hc["x" .. tostring(x)]
				if type(col) == "table" then
					for y = 1, 10 do
						local c = col["y" .. tostring(y)]
						if type(c) == "table" and c.Type then
							beeCount = beeCount + 1
							levelSum = levelSum + (tonumber(c.Lvl) or 0)
							if type(c.Traits) == "table" then
								for ti = 1, #c.Traits do
									if c.Traits[ti] == "Gifted" then
										giftedCount = giftedCount + 1
										break
									end
								end
							end
						end
					end
				end
			end
		end
		local combosCount = 0
		if type(st.HiveCombos) == "table" and type(st.HiveCombos.Active) == "table" then
			for _, v in pairs(st.HiveCombos.Active) do
				if v then
					combosCount = combosCount + 1
				end
			end
		end
		local hat = nil
		if type(st.EquippedAccessories) == "table" and st.EquippedAccessories.Hat then
			hat = tostring(st.EquippedAccessories.Hat)
		end
		local avgLvl = 0
		if beeCount > 0 then
			avgLvl = math.floor((levelSum / beeCount) * 100 + 0.5) / 100
		end
		return {
			beeCount = beeCount,
			giftedCount = giftedCount,
			avgLevel = avgLvl,
			collector = st.EquippedCollector and tostring(st.EquippedCollector) or nil,
			hat = hat,
			activeCombosCount = combosCount,
		}
	end

	G.Readers = G.Readers or {}
	G.Readers.Stats = R
	return R
end

-- >>> module: readers/world.lua
_G.BlueHiveSync._mods["readers/world"] = function()
	-- readers/world.lua — Read-only FlowerZones lookup, Hive Phase state, and LocalPlanters reader.
	local G = _G.BlueHiveSync
	local LP = G.Account.LP
	local D = G.Data
	local Env = G.Env

	local W = {}

	function W.loadZones()
		Env.tClear(D.zones)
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
				D.zones[#D.zones + 1] = {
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

	function W.findField(pos)
		if not pos then
			return nil
		end
		if #D.zones == 0 then
			W.loadZones()
		end
		local x = pos.X
		local y = pos.Y
		local z = pos.Z
		for i = 1, #D.zones do
			local q = D.zones[i]
			if x >= q[2] and x <= q[3] and y >= q[4] and y <= q[5] and z >= q[6] and z <= q[7] then
				return q[1]
			end
		end
		return nil
	end

	function W.nectarOf(field)
		if not field then
			return "Unknown"
		end
		for nectar, list in pairs(D.nFields) do
			for i = 1, #list do
				if list[i] == field then
					return nectar
				end
			end
		end
		return "Unknown"
	end

	function W.state()
		-- 2 = Converting, 1 = Gathering (inside FlowerZone), 0 = Other
		local hv = LP:FindFirstChild("Honeycomb")
		local hive = hv and hv.Value or nil
		if hive then
			local ph = hive:FindFirstChild("Phase")
			if ph and tostring(ph.Value) ~= "Idle" then
				return 2, nil
			end
		end
		local ch = LP.Character
		local rt = ch and ch:FindFirstChild("HumanoidRootPart") or nil
		if rt then
			local f = W.findField(rt.Position)
			if f then
				return 1, f
			end
		end
		return 0, nil
	end

	function W.planters()
		local out = {}
		local plMod = G.Mods and G.Mods.Planters
		if plMod and type(plMod.CheckForNearbyHarvestablePlanters) == "function" and type(Env.getUpval) == "function" then
			local ok, ps = pcall(Env.getUpval, plMod.CheckForNearbyHarvestablePlanters, 1)
			if ok and type(ps) == "table" then
				for _, p in pairs(ps) do
					if type(p) == "table" and p.Type then
						local f = W.findField(p.Pos) or "Unknown"
						local gp = tonumber(p.GrowthPercent) or 0
						if gp <= 1.01 then
							gp = gp * 100
						end
						out[#out + 1] = {
							name = tostring(p.Type) .. " Planter",
							field = f,
							nectar = W.nectarOf(f),
							growthPct = Env.clamp(math.floor(gp + 0.5), 0, 100),
							puffshroom = p.Puffshroom == true,
						}
						if #out >= 5 then
							break
						end
					end
				end
			end
		end
		return out
	end

	G.Readers = G.Readers or {}
	G.Readers.World = W
	return W
end

-- >>> module: readers/buffs.lua
_G.BlueHiveSync._mods["readers/buffs"] = function()
	-- readers/buffs.lua — Read-only BuffTile.GetBuffTile upvalue reader (28 buffs + 5 nectars).
	local G = _G.BlueHiveSync
	local U = G.Util
	local D = G.Data
	local Env = G.Env
	local Stats = G.Readers.Stats

	local B = {}

	function B.read()
		local out = {}
		if not G.Mods.BuffTile or type(G.Mods.BuffTile.GetBuffTile) ~= "function" then
			G.Mods.BuffTile = Stats.req("Gui", "TileDisplay", "BuffTile")
		end
		local bt = G.Mods.BuffTile
		if not bt or type(bt.GetBuffTile) ~= "function" or type(Env.getUpval) ~= "function" then
			return out, false
		end

		local ok1, g1 = pcall(Env.getUpval, bt.GetBuffTile, 1)
		local ok2, g2 = pcall(Env.getUpval, bt.GetBuffTile, 2)
		local t1 = (ok1 and type(g1) == "table" and g1.TilesByTag) or nil
		local t2 = (ok2 and type(g2) == "table" and g2.TilesByTag) or nil
		if not t1 and not t2 then
			return out, false
		end

		local now = U.srvNow()

		local function tile(tag)
			if t1 and t1[tag] then
				return t1[tag]
			end
			if t2 and t2[tag] then
				return t2[tag]
			end
			return nil
		end

		local function scaled(tag, base, span, maxDur)
			local tl = tile(tag)
			if tl and type(tl.TimerStart) == "number" and type(tl.TimerDur) == "number" and tl.TimerDur > 0 then
				local rem = math.max(0, tl.TimerDur - (now - tl.TimerStart))
				local denom = maxDur or tl.TimerDur
				local frac = Env.clamp(rem / denom, 0, 1)
				return base + span * frac
			end
			return 0
		end

		for k, tag in pairs(D.combo) do
			local tl = tile(tag)
			if tl then
				out[k] = math.max(0, math.floor((tonumber(tl.Combo) or 1) + 0.5))
			else
				out[k] = 0
			end
		end

		for k, tag in pairs(D.bool) do
			if tile(tag) then
				out[k] = 1
			else
				out[k] = 0
			end
		end

		if tile("Guiding Star Aura") or tile("Guiding Star Aura+") then
			out.guiding = 1
		else
			out.guiding = 0
		end

		local bearOn = 0
		for i = 1, #D.bears do
			if tile(D.bears[i]) then
				bearOn = 1
				break
			end
		end
		out.bear = bearOn

		out.bloat = U.r2(scaled("Bubble Bloat", 1, 5))
		out.tideblessing = U.r2(scaled("Tide Blessing", 1.01, 0.19))

		for k, tag in pairs(D.nectars) do
			out[k] = Env.clamp(math.floor(scaled(tag, 0, 100, 86400) + 0.5), 0, 100)
		end

		return out, true
	end

	G.Readers = G.Readers or {}
	G.Readers.Buffs = B
	return B
end

-- >>> module: readers/beequips.lua
_G.BlueHiveSync._mods["readers/beequips"] = function()
	-- readers/beequips.lua — Read-only BeequipFile resolver for per-item bee stats, hive bonuses & granted abilities.
	local G = _G.BlueHiveSync
	local RS = G.Services.RS
	local U = G.Util

	local R = {}

	local function deepClone(val, seen)
		if type(val) ~= "table" then
			return val
		end
		local s = seen or {}
		if s[val] then
			return nil
		end
		s[val] = true
		local out = {}
		for k, v in pairs(val) do
			if type(v) ~= "function" then
				out[k] = deepClone(v, s)
			end
		end
		s[val] = nil
		return out
	end

	local function isFiniteNumber(v)
		return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
	end

	local function formatId(ids)
		if type(ids) ~= "table" then
			return nil
		end
		local parts = {}
		local n = 0
		for k in pairs(ids) do
			if type(k) == "number" and k >= 1 and math.floor(k) == k then
				if k > n then
					n = k
				end
			end
		end
		for i = 1, n do
			local v = ids[i]
			if v ~= nil and tostring(v) ~= "" then
				parts[#parts + 1] = tostring(v)
			end
		end
		if #parts == 0 then
			return nil
		end
		return table.concat(parts, ":")
	end

	local function getBeequipFileMod()
		if G.Mods and G.Mods.BeequipFile then
			return G.Mods.BeequipFile
		end
		local bqRoot = RS:FindFirstChild("Beequips")
		if not bqRoot then
			return nil
		end
		if bqRoot:IsA("ModuleScript") then
			pcall(require, bqRoot)
		end
		local bfInst = bqRoot:FindFirstChild("BeequipFile")
		if not bfInst or not bfInst:IsA("ModuleScript") then
			return nil
		end
		local ok, mod = pcall(require, bfInst)
		if ok and type(mod) == "table" then
			G.Mods = G.Mods or {}
			G.Mods.BeequipFile = mod
			return mod
		end
		return nil
	end

	local function normalizeBeeMods(rawMods)
		if type(rawMods) ~= "table" then
			return nil
		end
		local out = {}
		local hasAny = false
		for _, entry in pairs(rawMods) do
			if type(entry) == "table" and entry.Stat ~= nil and isFiniteNumber(entry.Value) then
				out[tostring(entry.Stat)] = entry.Value
				hasAny = true
			end
		end
		if not hasAny then
			return nil
		end
		return out
	end

	local function normalizeHiveBonuses(rawBonuses)
		local out = {}
		if type(rawBonuses) == "table" then
			for i = 1, #rawBonuses do
				local b = rawBonuses[i]
				if type(b) == "table" and b.Type ~= nil and isFiniteNumber(b.Value) then
					local rec = {
						Type = tostring(b.Type),
						Value = b.Value,
					}
					if b.Op ~= nil then
						rec.Op = tostring(b.Op)
					end
					if isFiniteNumber(b.FromUpgrade) then
						rec.FromUpgrade = b.FromUpgrade
					end
					if isFiniteNumber(b.UpgradeValue) then
						rec.UpgradeValue = b.UpgradeValue
					end
					if type(b.Params) == "table" then
						local cleanParams = {}
						local hasP = false
						for pk, pv in pairs(b.Params) do
							local pt = type(pv)
							if pt == "string" or pt == "number" or pt == "boolean" then
								cleanParams[tostring(pk)] = pv
								hasP = true
							end
						end
						if hasP then
							rec.Params = cleanParams
						end
					end
					out[#out + 1] = rec
				end
			end
		end
		return U.arr(out)
	end

	local function collectAbilityNames(src, out, seen)
		if type(src) == "string" then
			local s = U.trim(src)
			if s ~= "" and not seen[s] then
				seen[s] = true
				out[#out + 1] = s
			end
			return
		end
		if type(src) ~= "table" then
			return
		end
		for k, v in pairs(src) do
			local name = nil
			if type(v) == "string" then
				name = v
			elseif type(v) == "table" then
				local cand = v.Name or v.Ability or v.BeeAbility or v.Type
				if type(cand) == "string" then
					name = cand
				end
			elseif v == true and type(k) == "string" then
				name = k
			end
			if name then
				local s = U.trim(name)
				if s ~= "" and not seen[s] then
					seen[s] = true
					out[#out + 1] = s
				end
			end
		end
	end

	local function normalizeAbilities(rawAbilities, methodAbilities)
		local out = {}
		local seen = {}
		collectAbilityNames(rawAbilities, out, seen)
		collectAbilityNames(methodAbilities, out, seen)
		table.sort(out)
		return U.arr(out)
	end

	local function resolveOne(BF, rawFile, beeType)
		if type(rawFile) ~= "table" or not rawFile.T then
			return nil
		end
		local clone = deepClone(rawFile)
		local okF, inst = pcall(BF.FromData, clone)
		if not okF or type(inst) ~= "table" then
			okF, inst = pcall(BF.FromData, BF, clone)
		end
		if not okF or type(inst) ~= "table" then
			return nil
		end

		local rawBeeMods, rawHiveBonuses, rawAbilities = nil, nil, nil
		if type(inst.GenerateModifiers) == "function" then
			local okG, r1, r2, r3 = pcall(inst.GenerateModifiers, inst)
			if okG then
				rawBeeMods = r1
				rawHiveBonuses = r2
				rawAbilities = r3
			end
		end

		local methodAbilities = nil
		if type(inst.GetAbilitiesForBee) == "function" then
			local targetBee = (type(beeType) == "string" and beeType ~= "") and beeType or "Basic"
			local okA, ab = pcall(inst.GetAbilitiesForBee, inst, targetBee)
			if okA then
				methodAbilities = ab
			end
		end

		local entry = {
			hiveBonuses = normalizeHiveBonuses(rawHiveBonuses),
			abilities = normalizeAbilities(rawAbilities, methodAbilities),
		}
		local beeStats = normalizeBeeMods(rawBeeMods)
		if beeStats then
			entry.beeStats = beeStats
		end
		if type(inst.GetQuality) == "function" then
			local okQ, q = pcall(inst.GetQuality, inst)
			if okQ and isFiniteNumber(q) then
				entry.quality = q
			end
		end
		return entry
	end

	function R.resolveAll(stats)
		if type(stats) ~= "table" then
			return nil
		end
		local BF = getBeequipFileMod()
		if not BF or type(BF.FromData) ~= "function" then
			return nil
		end

		local resolved = {}
		local count = 0

		local function record(rawFile, fallbackKey, beeType)
			local entry = resolveOne(BF, rawFile, beeType)
			if not entry then
				return
			end
			local key = formatId(rawFile and rawFile.IDs) or fallbackKey
			if key then
				resolved[key] = entry
				count = count + 1
			end
		end

		-- 1. Equipped beequips from Honeycomb
		local hc = stats.Honeycomb
		if type(hc) == "table" then
			for x = 1, 5 do
				local col = hc["x" .. tostring(x)]
				if type(col) == "table" then
					for y = 1, 10 do
						local cell = col["y" .. tostring(y)]
						if type(cell) == "table" and type(cell.Equips) == "table" then
							local beeType = cell.Type and tostring(cell.Type) or nil
							for _, eq in pairs(cell.Equips) do
								if type(eq) == "table" and eq.T then
									record(eq, "slot:" .. tostring(x) .. "," .. tostring(y), beeType)
								end
							end
						end
					end
				end
			end
		end

		local bq = stats.Beequips
		if type(bq) == "table" then
			-- 2. Unassigned Case beequips
			if type(bq.Case) == "table" then
				for idx, caseEntry in pairs(bq.Case) do
					if type(caseEntry) == "table" and caseEntry.BX == nil and caseEntry.BY == nil then
						local ft = (type(caseEntry.File) == "table") and caseEntry.File or (caseEntry.T and caseEntry or nil)
						if type(ft) == "table" and ft.T then
							record(ft, "case:" .. tostring(idx), nil)
						end
					end
				end
			end

			-- 3. Storage beequips
			if type(bq.Storage) == "table" then
				for idx, item in pairs(bq.Storage) do
					if type(item) == "table" and item.T then
						record(item, "storage:" .. tostring(idx), nil)
					end
				end
			end
		end

		if count == 0 then
			return nil
		end
		return resolved
	end

	G.Readers = G.Readers or {}
	G.Readers.Beequips = R
	return R
end

-- >>> module: readers/perf.lua
_G.BlueHiveSync._mods["readers/perf"] = function()
	-- readers/perf.lua — Zero-allocation RenderStepped FPS/frame-time accumulator & ping/server reader.
	local G = _G.BlueHiveSync
	local Players = G.Services.Players
	local LP = G.Account.LP
	local ST = G.State

	local P = {}

	local RunService = nil
	local StatsService = nil
	pcall(function()
		RunService = game:GetService("RunService")
	end)
	pcall(function()
		StatsService = game:GetService("Stats")
	end)

	local frames = 0
	local dtSum = 0
	local maxDt = 0
	local drops = 0
	local freezes = 0
	local hooked = false

	local function round1(v)
		if type(v) ~= "number" or v ~= v then
			return nil
		end
		return math.floor(v * 10 + 0.5) / 10
	end

	function P.init()
		if hooked or not RunService then
			return
		end
		hooked = true
		local ok, conn = pcall(function()
			return RunService.RenderStepped:Connect(function(dt)
				frames = frames + 1
				dtSum = dtSum + dt
				if dt > maxDt then
					maxDt = dt
				end
				if dt > 0.05 then
					drops = drops + 1
				end
				if dt > 0.25 then
					freezes = freezes + 1
				end
			end)
		end)
		if ok and conn then
			ST.conns[#ST.conns + 1] = conn
		end
	end

	local function readPingMs()
		local ping = nil
		if StatsService then
			pcall(function()
				local net = StatsService:FindFirstChild("Network")
				local ssi = net and net:FindFirstChild("ServerStatsItem")
				local dp = ssi and ssi:FindFirstChild("Data Ping")
				if dp and type(dp.GetValue) == "function" then
					local v = tonumber(dp:GetValue())
					if type(v) == "number" and v == v and v >= 0 then
						ping = v
					end
				end
			end)
		end
		if ping == nil then
			pcall(function()
				local np = LP:GetNetworkPing()
				if type(np) == "number" and np == np and np >= 0 then
					ping = np * 1000
				end
			end)
		end
		if ping == nil then
			return nil
		end
		return math.floor(ping + 0.5)
	end

	local function readPhysFps()
		local fps = nil
		pcall(function()
			local v = workspace:GetRealPhysicsFPS()
			if type(v) == "number" and v == v and v >= 0 then
				fps = round1(v)
			end
		end)
		return fps
	end

	local function readUptimeSec()
		local sec = nil
		pcall(function()
			local v = workspace.DistributedGameTime
			if type(v) == "number" and v == v and v >= 0 then
				sec = math.floor(v)
			end
		end)
		return sec
	end

	function P.sample()
		local curFrames = frames
		local curDtSum = dtSum
		local curMaxDt = maxDt
		local curDrops = drops
		local curFreezes = freezes

		frames = 0
		dtSum = 0
		maxDt = 0
		drops = 0
		freezes = 0

		local fps = nil
		if curDtSum > 0 and curFrames > 0 then
			fps = round1(curFrames / curDtSum)
		end

		return {
			pingMs = readPingMs(),
			fps = fps,
			physFps = readPhysFps(),
			maxFrameMs = math.floor(curMaxDt * 1000 + 0.5),
			drops = curDrops,
			freezes = curFreezes,
			uptimeSec = readUptimeSec(),
			players = #Players:GetPlayers(),
			jobId = tostring(game.JobId or ""),
		}
	end

	P.init()

	G.Readers = G.Readers or {}
	G.Readers.Perf = P
	return P
end

-- >>> module: readers/events.lua
_G.BlueHiveSync._mods["readers/events"] = function()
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
end

-- >>> module: readers/telemetry.lua
_G.BlueHiveSync._mods["readers/telemetry"] = function()
	-- readers/telemetry.lua — Hourly rolling StatMonitor v2.0 buffer + crash/rejoin backup.
	local G = _G.BlueHiveSync
	local U = G.Util
	local Env = G.Env
	local Const = G.Const
	local D = G.Data
	local LP = G.Account.LP
	local BADGE = G.Account.BADGE
	local Stats = G.Readers.Stats
	local World = G.Readers.World
	local Buffs = G.Readers.Buffs

	local T = {}
	local lastEndSnap = nil

	local function defaultQuality()
		return {
			buffSamplesActual = 0,
			buffReadFails = 0,
			cacheReadFails = 0,
			honeySamplesActual = 0,
			perfSamplesActual = 0,
			maxSampleGapSec = 0,
			duplicateDrops = 0,
			resumedFromDisk = false,
			rejoinedServer = false,
			gapBeforeWindowSec = 0,
			collectorErrors = {},
		}
	end

	local function recordCollectorError(buf, msg)
		if not buf or not buf.quality then
			return
		end
		local errs = buf.quality.collectorErrors
		if type(errs) ~= "table" then
			errs = {}
			buf.quality.collectorErrors = errs
		end
		if #errs < 10 then
			errs[#errs + 1] = tostring(msg):sub(1, 100)
		end
	end

	local function readUptimeSec()
		local sec = nil
		pcall(function()
			local v = workspace.DistributedGameTime
			if type(v) == "number" and v == v and v >= 0 then
				sec = math.floor(v)
			end
		end)
		return sec
	end

	local function readHatName(st)
		if type(st) == "table" and type(st.EquippedAccessories) == "table" and st.EquippedAccessories.Hat then
			return tostring(st.EquippedAccessories.Hat)
		end
		return nil
	end

	local function readCollectorName(st)
		if type(st) == "table" and st.EquippedCollector then
			return tostring(st.EquippedCollector)
		end
		return nil
	end

	function T.newBuf(o12, ss, sl, seed)
		local now = os.time()
		local st = Stats.readCache()
		local ch = (seed and seed.ch) or (st and tonumber(st.Honey)) or 0
		local cl = (seed and seed.cl) or (st and st.Totals and tonumber(st.Totals.Honey)) or ch
		local wStart = (seed and seed.now) or now
		local startCounters = (seed and seed.counters) or Stats.totals(st)
		local startPollen = (seed and seed.pollen) or Stats.pollenSnap(st)
		local startCollectibles = (seed and seed.collectibles) or Stats.collectiblesSnap(st)
		local startHappenings = (seed and seed.happenings) or Stats.happeningsSnap(st)
		local startScalars = (seed and seed.scalars) or Stats.farmingScalars(st)
		local startAbilities = (seed and seed.abilities) or Stats.abilitiesSnap(st)
		local startBalloon = nil
		if seed and seed.hasBalloon then
			startBalloon = seed.balloon
		else
			startBalloon = Stats.balloon(st)
		end
		local q = defaultQuality()
		if seed and seed.now then
			q.gapBeforeWindowSec = math.max(0, now - seed.now)
		end
		return {
			windowStart = wStart,
			lastBuffTick = -1,
			lastBuffSampleAt = now,
			lastHoneyMin = 0,
			last12hIdx = -1,
			sessionStart = ss or wStart,
			sessionStartLifetimeHoney = sl or cl,
			startCounters = startCounters,
			startPollen = startPollen,
			startCollectibles = startCollectibles,
			startHappenings = startHappenings,
			startScalars = startScalars,
			startAbilities = startAbilities,
			startBalloon = startBalloon,
			balloonPeak = startBalloon and math.max(startBalloon.pollen or 0, startBalloon.pollenReached or 0) or 0,
			lastBalloonPollen = startBalloon and startBalloon.pollen or nil,
			balloon = {},
			perf = {},
			hiveChanges = {},
			rejoinEvents = {},
			lastHat = readHatName(st),
			lastCollector = readCollectorName(st),
			lastSigHash = "",
			buffRanges = {},
			honeyPerMin = { { m = 0, t = 0, h = ch, lh = cl } },
			honey12h = o12 or { { t = 0, h = ch } },
			backpack = {},
			statusChanges = {},
			fields = {},
			buffs = {},
			lastBuffVals = {},
			disconnects = 0,
			serverChanges = 0,
			lastJobId = tostring(game.JobId or ""),
			uptimeStart = readUptimeSec(),
			quality = q,
		}
	end

	local function saveBufNow()
		if G.Buffer then
			U.writeJson(Const.BUF_FILE, G.Buffer)
		end
	end

	local restored = U.readJson(Const.BUF_FILE)
	local maxBufAge = Const.MAX_BUFFER_AGE_SEC or 7200
	if G.State.resumedSession and restored and type(restored.windowStart) == "number" and (os.time() - restored.windowStart <= maxBufAge) then
		local listKeys = {
			"lastBuffVals",
			"buffs",
			"backpack",
			"statusChanges",
			"fields",
			"honeyPerMin",
			"honey12h",
			"startCounters",
			"perf",
			"balloon",
			"hiveChanges",
			"rejoinEvents",
			"buffRanges",
		}
		for i = 1, #listKeys do
			local k = listKeys[i]
			restored[k] = restored[k] or {}
		end
		if type(restored.quality) ~= "table" then
			restored.quality = defaultQuality()
		else
			local def = defaultQuality()
			for k, v in pairs(def) do
				if restored.quality[k] == nil then
					restored.quality[k] = v
				end
			end
		end
		restored.quality.resumedFromDisk = true
		if G.State.rejoinedServer then
			restored.disconnects = (tonumber(restored.disconnects) or 0) + 1
			restored.serverChanges = (tonumber(restored.serverChanges) or 0) + 1
			restored.quality.rejoinedServer = true
		end
		-- Backward-compatible defaults for newly added baseline snapshots
		local stNow = Stats.readCache()
		restored.startPollen = restored.startPollen or Stats.pollenSnap(stNow)
		restored.startCollectibles = restored.startCollectibles or Stats.collectiblesSnap(stNow)
		restored.startHappenings = restored.startHappenings or Stats.happeningsSnap(stNow)
		restored.startScalars = restored.startScalars or Stats.farmingScalars(stNow)
		restored.startAbilities = restored.startAbilities or Stats.abilitiesSnap(stNow)
		restored.lastJobId = tostring(game.JobId or restored.lastJobId or "")
		restored.serverChanges = tonumber(restored.serverChanges) or 0
		restored.balloonPeak = tonumber(restored.balloonPeak) or 0
		G.Buffer = restored
		saveBufNow()
	else
		G.Buffer = T.newBuf()
		G.State.anchorAt = G.Buffer.windowStart
		G.State.nextAt = G.Buffer.windowStart + Const.SYNC_SEC
		saveBufNow()
	end

	function T.saveBuf()
		saveBufNow()
	end

	function T.recordRejoinEvent(ev)
		local buf = G.Buffer
		if not buf or type(ev) ~= "table" then
			return
		end
		if type(buf.rejoinEvents) ~= "table" then
			buf.rejoinEvents = {}
		end
		if #buf.rejoinEvents >= 12 then
			table.remove(buf.rejoinEvents, 1)
		end
		local now = os.time()
		local wStart = tonumber(buf.windowStart) or now
		local entry = {
			ts = now,
			sec = math.max(0, math.min(3600, now - wStart)),
			kind = tostring(ev.kind or "disconnect"),
			reason = tostring(ev.reason or ""):sub(1, 80),
		}
		if tonumber(ev.code) ~= nil then
			entry.code = tonumber(ev.code)
		end
		if ev.target ~= nil and tostring(ev.target) ~= "" then
			entry.target = tostring(ev.target):sub(1, 24)
		end
		if tonumber(ev.downtimeSec) ~= nil then
			entry.downtimeSec = math.max(0, math.floor(tonumber(ev.downtimeSec) or 0))
		end
		buf.rejoinEvents[#buf.rejoinEvents + 1] = entry
		saveBufNow()
	end

	function T.getLastEndSnap()
		return lastEndSnap
	end

	function T.resetBuf(keep, seed)
		local o12, ss, sl, pe, pa
		local old = G.Buffer
		if keep and old then
			o12 = {}
			for i = 1, #old.honey12h do
				local pt = old.honey12h[i]
				local nt = (tonumber(pt.t) or 0) - 15
				if nt >= 0 then
					o12[#o12 + 1] = { t = nt, h = pt.h }
				end
			end
			ss = old.sessionStart
			sl = old.sessionStartLifetimeHoney
			local cl = (seed and seed.cl)
			if not cl then
				local st = Stats.readCache()
				cl = (st and st.Totals and tonumber(st.Totals.Honey)) or 0
			end
			if #old.honeyPerMin >= 2 then
				local f = old.honeyPerMin[1]
				pe = math.max(0, cl - (tonumber(f.lh) or tonumber(f.h) or 0))
			end
			pa = math.floor(math.max(0, cl - sl) / math.max(60, os.time() - ss) * 3600)
		end
		if G.Readers and G.Readers.Events and type(G.Readers.Events.reset) == "function" then
			pcall(G.Readers.Events.reset)
		end
		G.Buffer = T.newBuf(o12, ss, sl, seed)
		G.Buffer.prevHoneyEarned = pe
		G.Buffer.prevHourlyAvg = pa
		lastEndSnap = nil
		T.saveBuf()
	end

	local function updateBuffRanges(buf, snap)
		local keys = D.rangeBuffs
		if not keys then
			return
		end
		for i = 1, #keys do
			local k = keys[i]
			local v = tonumber(snap[k])
			if v ~= nil then
				local r = buf.buffRanges[k]
				if not r then
					buf.buffRanges[k] = { s = v, min = v, max = v, e = v }
				else
					if v < r.min then
						r.min = v
					end
					if v > r.max then
						r.max = v
					end
					r.e = v
				end
			end
		end
	end

	function T.sampleBuff()
		local buf = G.Buffer
		if not G.Config.recordGraphs or not buf then
			return
		end
		local now = os.time()
		local el = math.max(0, now - buf.windowStart)
		local sec = math.min(3600, el)
		local tick = Env.clamp(math.floor(el / Const.BUFF_SEC), 0, 600)

		if buf.lastBuffSampleAt then
			local gap = math.max(0, now - buf.lastBuffSampleAt)
			if gap > (buf.quality.maxSampleGapSec or 0) then
				buf.quality.maxSampleGapSec = gap
			end
		end
		buf.lastBuffSampleAt = now

		local st, f = World.state()
		G.Live.state = st
		if f then
			G.Live.field = f
		elseif st == 2 then
			G.Live.field = "At Hive"
		else
			G.Live.field = "Other"
		end

		if buf.lastStatus ~= st then
			buf.lastStatus = st
			buf.statusChanges[#buf.statusChanges + 1] = { sec, st }
		end
		if f and buf.lastField ~= f then
			buf.lastField = f
			buf.fields[#buf.fields + 1] = { sec, f }
		end

		local bp = Stats.bagPct()
		if bp ~= nil then
			G.Live.bag = bp
			if buf.lastBag == nil or math.abs(bp - buf.lastBag) >= 1 or tick % 5 == 0 then
				buf.lastBag = bp
				buf.backpack[#buf.backpack + 1] = { sec, bp }
			end
		end

		if tick ~= buf.lastBuffTick then
			buf.lastBuffTick = tick
			local okCall, snap, buffOk = pcall(Buffs.read)
			if not okCall then
				buf.quality.buffReadFails = (buf.quality.buffReadFails or 0) + 1
				recordCollectorError(buf, "Buffs.read: " .. tostring(snap))
			elseif buffOk == false then
				buf.quality.buffReadFails = (buf.quality.buffReadFails or 0) + 1
			elseif type(snap) == "table" then
				buf.quality.buffSamplesActual = (buf.quality.buffSamplesActual or 0) + 1
				for k, v in pairs(snap) do
					if buf.lastBuffVals[k] ~= v then
						buf.lastBuffVals[k] = v
						buf.buffs[k] = buf.buffs[k] or {}
						buf.buffs[k][#buf.buffs[k] + 1] = { tick, v }
					end
				end
				updateBuffRanges(buf, snap)
				G.Live.blessing = snap.blessing or 0
				G.Live.bloat = snap.bloat or 0
				G.Live.tide = snap.tideblessing or 0
				G.Live.n = {
					com = snap.comforting or 0,
					mot = snap.motivating or 0,
					sat = snap.satisfying or 0,
					ref = snap.refreshing or 0,
					inv = snap.invigorating or 0,
				}
			end
		end

		if G.Readers and G.Readers.Events and type(G.Readers.Events.sweepExpired) == "function" then
			pcall(G.Readers.Events.sweepExpired)
		end
	end

	function T.samplePerf()
		local buf = G.Buffer
		if not G.Config.recordGraphs or not buf then
			return
		end
		local el = math.max(0, os.time() - buf.windowStart)
		local sec = math.min(3600, el)

		if G.Readers and G.Readers.Perf and type(G.Readers.Perf.sample) == "function" then
			local okP, ps = pcall(G.Readers.Perf.sample)
			if okP and type(ps) == "table" then
				if #buf.perf < 130 then
					buf.perf[#buf.perf + 1] = {
						sec,
						ps.pingMs ~= nil and ps.pingMs or -1,
						ps.fps ~= nil and ps.fps or -1,
						ps.physFps ~= nil and ps.physFps or -1,
						ps.maxFrameMs or 0,
						ps.drops or 0,
						ps.freezes or 0,
						ps.players or 0,
					}
				end
				buf.quality.perfSamplesActual = (buf.quality.perfSamplesActual or 0) + 1
				if ps.jobId and ps.jobId ~= "" and buf.lastJobId and buf.lastJobId ~= "" and ps.jobId ~= buf.lastJobId then
					buf.serverChanges = (tonumber(buf.serverChanges) or 0) + 1
					buf.lastJobId = ps.jobId
				elseif ps.jobId and ps.jobId ~= "" then
					buf.lastJobId = ps.jobId
				end
			elseif not okP then
				recordCollectorError(buf, "Perf.sample: " .. tostring(ps))
			end
		end

		local st = Stats.readCache()
		local b = Stats.balloon(st)
		if b then
			local pk = math.max(b.pollen or 0, b.pollenReached or 0)
			if pk > (buf.balloonPeak or 0) then
				buf.balloonPeak = pk
			end
			if #buf.balloon < 130 and (buf.lastBalloonPollen == nil or buf.lastBalloonPollen ~= b.pollen) then
				buf.lastBalloonPollen = b.pollen
				buf.balloon[#buf.balloon + 1] = { sec, b.pollen }
			end
		end
	end

	local function checkHiveChanges(buf, st, sec)
		if #buf.hiveChanges >= 25 then
			return
		end
		local curHat = readHatName(st)
		local prevHat = buf.lastHat
		if curHat and prevHat and curHat ~= prevHat then
			buf.hiveChanges[#buf.hiveChanges + 1] = { sec, "hat", prevHat .. " -> " .. curHat }
		end
		if curHat then
			buf.lastHat = curHat
		end

		local curCol = readCollectorName(st)
		local prevCol = buf.lastCollector
		if curCol and prevCol and curCol ~= prevCol then
			buf.hiveChanges[#buf.hiveChanges + 1] = { sec, "collector", prevCol .. " -> " .. curCol }
		end
		if curCol then
			buf.lastCollector = curCol
		end

		local curSig = T.computeStructuralSig(st)
		if curSig ~= "" and buf.lastSigHash and buf.lastSigHash ~= "" and curSig ~= buf.lastSigHash then
			if curHat == prevHat and curCol == prevCol then
				buf.hiveChanges[#buf.hiveChanges + 1] = { sec, "hive", "layout/stats changed" }
			end
		end
		if curSig ~= "" then
			buf.lastSigHash = curSig
		end
	end

	function T.sampleHoney()
		local buf = G.Buffer
		if not G.Config.recordGraphs or not buf then
			return
		end
		local st = Stats.readCache()
		if not st then
			buf.quality.cacheReadFails = (buf.quality.cacheReadFails or 0) + 1
			return
		end
		local el = math.max(0, os.time() - buf.windowStart)
		local m = Env.clamp(math.floor(el / 60), 0, 60)
		local ch = tonumber(st.Honey) or 0
		local cl = (st.Totals and tonumber(st.Totals.Honey)) or ch

		if m > (buf.lastHoneyMin or 0) then
			buf.lastHoneyMin = m
			buf.honeyPerMin[#buf.honeyPerMin + 1] = { m = m, t = el, h = ch, lh = cl }
			buf.quality.honeySamplesActual = (buf.quality.honeySamplesActual or 0) + 1
			local f = buf.honeyPerMin[1]
			if f and el >= 60 then
				local gain = math.max(0, cl - (tonumber(f.lh) or tonumber(f.h) or 0))
				G.Live.estHph = math.floor(gain / el * 3600)
			end
		elseif m < (buf.lastHoneyMin or 0) then
			buf.quality.duplicateDrops = (buf.quality.duplicateDrops or 0) + 1
		end

		local h12 = Env.clamp(math.floor(el / 240), 0, 15) + 165
		if h12 ~= buf.last12hIdx then
			buf.last12hIdx = h12
			buf.honey12h[#buf.honey12h + 1] = { t = h12, h = ch }
			if #buf.honey12h > 185 then
				table.remove(buf.honey12h, 1)
			end
		end

		pcall(checkHiveChanges, buf, st, math.min(3600, el))
		T.saveBuf()
	end

	local function asArr(list)
		local out = {}
		if type(list) == "table" then
			for i = 1, #list do
				out[i] = list[i]
			end
		end
		return U.arr(out)
	end

	function T.buildTelemetry(isTest)
		local buf = G.Buffer
		if not buf then
			return nil
		end
		local now = os.time()
		local st = Stats.readCache()
		local ch = (st and tonumber(st.Honey)) or 0
		local cl = (st and st.Totals and tonumber(st.Totals.Honey)) or ch
		local cc = Stats.totals(st)
		local sc = buf.startCounters or {}

		local endPollen = Stats.pollenSnap(st)
		local endCollectibles = Stats.collectiblesSnap(st)
		local endHappenings = Stats.happeningsSnap(st)
		local endScalars = Stats.farmingScalars(st)
		local endAbilities = Stats.abilitiesSnap(st)
		local endBalloon = Stats.balloon(st)
		local endHiveMeta = Stats.hiveMeta(st)

		if not isTest then
			lastEndSnap = {
				now = now,
				ch = ch,
				cl = cl,
				counters = cc,
				pollen = endPollen,
				collectibles = endCollectibles,
				happenings = endHappenings,
				scalars = endScalars,
				abilities = endAbilities,
				balloon = endBalloon,
				hasBalloon = true,
				hiveMeta = endHiveMeta,
			}
		end

		local hl = {}
		for i = 1, #buf.honeyPerMin do
			hl[i] = buf.honeyPerMin[i]
		end
		local el = math.max(0, now - buf.windowStart)
		local em = Env.clamp(math.floor(el / 60), 0, 60)
		if #hl == 0 then
			hl[1] = { m = em, t = el, h = ch, lh = cl }
		elseif em > (hl[#hl].m or 0) then
			hl[#hl + 1] = { m = em, t = el, h = ch, lh = cl }
		else
			-- Update latest point in place instead of creating a duplicate minute entry
			hl[#hl] = { m = hl[#hl].m, t = el, h = ch, lh = cl }
		end

		local buffsOut = {}
		if type(buf.buffs) == "table" then
			for k, v in pairs(buf.buffs) do
				if type(v) == "table" and #v > 0 then
					buffsOut[k] = asArr(v)
				end
			end
		end

		local evSnap = {
			tokenEfficiency = {},
			passiveUses = {},
			popStar = { peaks = U.arr({}), activePeak = 0, growEvents = 0, bloatCollects = 0 },
		}
		if G.Readers and G.Readers.Events and type(G.Readers.Events.snapshot) == "function" then
			local okE, resE = pcall(G.Readers.Events.snapshot)
			if okE and type(resE) == "table" then
				evSnap = resE
			end
		end

		local sp = buf.startPollen or { all = 0, converted = 0, convertedAtHive = 0, colors = {}, zones = {}, byTag = {} }
		local pollenOut = {
			all = math.max(0, endPollen.all - (sp.all or 0)),
			converted = math.max(0, endPollen.converted - (sp.converted or 0)),
			convertedAtHive = math.max(0, endPollen.convertedAtHive - (sp.convertedAtHive or 0)),
			colors = Stats.diffNumericMaps(sp.colors, endPollen.colors),
			zones = Stats.diffNumericMaps(sp.zones, endPollen.zones, 20),
			byTag = Stats.diffNumericMaps(sp.byTag, endPollen.byTag, 60),
		}

		local scalarDeltas = Stats.diffNumericMaps(buf.startScalars, endScalars)
		local triggerDeltas = Stats.diffNumericMaps(buf.startAbilities, endAbilities)

		local bPeak = buf.balloonPeak or 0
		if endBalloon and (endBalloon.pollenReached or 0) > bPeak then
			bPeak = endBalloon.pollenReached
		end

		local qualityOut = {}
		if type(buf.quality) == "table" then
			for k, v in pairs(buf.quality) do
				qualityOut[k] = v
			end
		end
		qualityOut.collectorErrors = asArr(qualityOut.collectorErrors)
		qualityOut.serverChanges = tonumber(buf.serverChanges) or 0
		qualityOut.uptimeStart = buf.uptimeStart
		qualityOut.uptimeEnd = readUptimeSec()

		return {
			version = Const.TELEMETRY_VERSION or "2.0",
			windowStart = buf.windowStart,
			windowEnd = now,
			sessionStart = buf.sessionStart,
			accountLabel = BADGE,
			username = LP.Name,
			executor = U.exec(),
			isTest = isTest == true,
			summary = {
				prevHoneyEarned = buf.prevHoneyEarned,
				prevHourlyAvg = buf.prevHourlyAvg,
				currentHoney = ch,
				sessionTotal = math.max(0, cl - (buf.sessionStartLifetimeHoney or cl)),
				sessionSeconds = math.max(60, now - (buf.sessionStart or now)),
				blessing = G.Live.blessing,
				bloat = G.Live.bloat,
				tide = G.Live.tide,
				clock = buf.lastBuffVals.clock or 0,
				mondo = buf.lastBuffVals.mondo or 0,
				nectars = {
					com = G.Live.n.com,
					mot = G.Live.n.mot,
					sat = G.Live.n.sat,
					ref = G.Live.n.ref,
					inv = G.Live.n.inv,
				},
				isBoosted = false,
				hiveMeta = endHiveMeta,
				buffRanges = buf.buffRanges,
				balloonStartPollen = buf.startBalloon and buf.startBalloon.pollen or nil,
				balloonEndPollen = endBalloon and endBalloon.pollen or nil,
				balloonPeakPollen = bPeak > 0 and bPeak or nil,
			},
			series = {
				honeyPerMin = asArr(hl),
				honey12h = asArr(buf.honey12h),
				backpack = asArr(buf.backpack),
				statusChanges = asArr(buf.statusChanges),
				fields = asArr(buf.fields),
				buffs = buffsOut,
				planters = asArr(World.planters()),
				perf = asArr(buf.perf),
				balloon = asArr(buf.balloon),
				hiveChanges = asArr(buf.hiveChanges),
				rejoinEvents = asArr(buf.rejoinEvents),
				pollen = pollenOut,
				abilities = {
					collectibles = Stats.diffNumericMaps(buf.startCollectibles, endCollectibles, 80),
					happenings = Stats.diffNumericMaps(buf.startHappenings, endHappenings),
					scalars = scalarDeltas,
					triggerDeltas = triggerDeltas,
					passiveUses = evSnap.passiveUses,
					tokenEfficiency = evSnap.tokenEfficiency,
					popStar = evSnap.popStar,
				},
				statDeltas = {
					bossKills = math.max(0, cc.bossKills - (sc.bossKills or 0)),
					vicKills = math.max(0, cc.vicKills - (sc.vicKills or 0)),
					bugKills = math.max(0, cc.bugKills - (sc.bugKills or 0)),
					planters = math.max(0, cc.planters - (sc.planters or 0)),
					questsDone = math.max(0, cc.questsDone - (sc.questsDone or 0)),
					balloonsCreated = math.max(0, cc.balloonsCreated - (sc.balloonsCreated or 0)),
					disconnects = buf.disconnects or 0,
				},
			},
			quality = qualityOut,
		}
	end

	-- Lightweight structural signature to detect meaningful hive/gear/amulet/beequip changes
	-- between 4-hour full snapshot uploads while keeping hourly StatMonitor telemetry active.
	function T.computeStructuralSig(stats)
		if type(stats) ~= "table" then
			return ""
		end
		local parts = {}
		parts[#parts + 1] = tostring(stats.EquippedCollector or "")
		parts[#parts + 1] = tostring(stats.EquippedSprinkler or "")
		if type(stats.EquippedAccessories) == "table" then
			local accKeys = {}
			for k in pairs(stats.EquippedAccessories) do
				accKeys[#accKeys + 1] = tostring(k)
			end
			table.sort(accKeys)
			for i = 1, #accKeys do
				local k = accKeys[i]
				parts[#parts + 1] = k .. "=" .. tostring(stats.EquippedAccessories[k] or "")
			end
		end
		-- Polar Power
		local pp = ""
		local mods = stats.Modifiers and stats.Modifiers.MaxBeeEnergy and stats.Modifiers.MaxBeeEnergy._ and stats.Modifiers.MaxBeeEnergy._.Mods
		if type(mods) == "table" then
			for i = 1, #mods do
				local m = mods[i]
				if type(m) == "table" and m.Src == "Polar Power" and type(m.Combo) == "number" then
					pp = tostring(math.floor(m.Combo + 0.5))
					break
				end
			end
		end
		parts[#parts + 1] = "pp:" .. pp
		-- Active Hive Combos
		local comboKeys = {}
		if type(stats.HiveCombos) == "table" and type(stats.HiveCombos.Active) == "table" then
			for k, v in pairs(stats.HiveCombos.Active) do
				if v then
					comboKeys[#comboKeys + 1] = tostring(type(v) == "string" and v or k)
				end
			end
			table.sort(comboKeys)
		end
		parts[#parts + 1] = "hc:" .. table.concat(comboKeys, ",")
		-- Beequip Case occupancy count
		local caseCnt = 0
		if type(stats.Beequips) == "table" and type(stats.Beequips.Case) == "table" then
			for _ in pairs(stats.Beequips.Case) do
				caseCnt = caseCnt + 1
			end
		end
		parts[#parts + 1] = "bq:" .. tostring(caseCnt)
		-- Amulets keys + mod count
		local amKeys = {}
		if type(stats.Amulets) == "table" then
			for k, v in pairs(stats.Amulets) do
				local mc = 0
				if type(v) == "table" and type(v.Mods) == "table" then
					mc = #v.Mods
				end
				amKeys[#amKeys + 1] = tostring(k) .. ":" .. tostring(mc)
			end
			table.sort(amKeys)
		end
		parts[#parts + 1] = "am:" .. table.concat(amKeys, ",")
		-- All 50 honeycomb cells
		local hc = stats.Honeycomb
		if type(hc) == "table" then
			for x = 1, 5 do
				local col = hc["x" .. tostring(x)]
				if type(col) == "table" then
					for y = 1, 10 do
						local c = col["y" .. tostring(y)]
						if type(c) == "table" and c.Type then
							local g = "0"
							if type(c.Traits) == "table" then
								for ti = 1, #c.Traits do
									if c.Traits[ti] == "Gifted" then
										g = "1"
										break
									end
								end
							end
							local mt = ""
							if type(c.Mutas) == "table" then
								for mk, mv in pairs(c.Mutas) do
									mt = tostring(mk) .. "=" .. tostring(mv)
									break
								end
							end
							local eqNames = {}
							if type(c.Equips) == "table" then
								for _, ev in pairs(c.Equips) do
									if type(ev) == "table" and ev.T then
										eqNames[#eqNames + 1] = tostring(ev.T)
									end
								end
								table.sort(eqNames)
							end
							parts[#parts + 1] = tostring(x) .. "," .. tostring(y) .. ":" .. tostring(c.Type) .. ":" .. tostring(c.Lvl or 0) .. ":" .. g .. ":" .. mt .. ":" .. table.concat(eqNames, "+")
						end
					end
				end
			end
		end
		return table.concat(parts, "|")
	end

	function T.buildTelemetryOnlyPayload()
		if not (G.Config.recordGraphs and G.Buffer) then
			return nil, "Telemetry recording disabled"
		end
		if (os.time() - G.Buffer.windowStart) < (Const.MIN_GRAPH_SEC or 2700) then
			return nil, "Waiting for hourly telemetry window"
		end
		local env = {
			action = "telemetry",
			accountUserId = LP.UserId,
			username = LP.Name,
			accountLabel = BADGE,
			executor = U.exec(),
			sendDiscord = G.Config.sendDiscord == true,
			hourlyTelemetry = T.buildTelemetry(false),
		}
		local h = G.GetWebhook()
		if h ~= "" then
			env.discordWebhook = h
		end
		return U.enc(env), nil
	end

	function T.buildPayload(withTele)
		local s = Stats.getStats(20)
		if not s then
			return nil, "ClientStatCache unavailable"
		end
		local sig = T.computeStructuralSig(s)
		local env = {
			snapshot = {
				exporterVersion = "2.5",
				timestamp = os.time(),
				user = {
					Name = LP.Name,
					DisplayName = LP.DisplayName,
					UserId = LP.UserId,
				},
				stats = s,
			},
			sendDiscord = G.Config.sendDiscord == true,
		}
		if G.Readers and G.Readers.Beequips and type(G.Readers.Beequips.resolveAll) == "function" then
			local okBq, resolvedBq = pcall(G.Readers.Beequips.resolveAll, s)
			if okBq and type(resolvedBq) == "table" then
				env.snapshot.resolvedBeequips = resolvedBq
			end
		end
		local h = G.GetWebhook()
		if h ~= "" then
			env.discordWebhook = h
		end
		if withTele and G.Config.recordGraphs and G.Buffer then
			if (os.time() - G.Buffer.windowStart) >= (Const.MIN_GRAPH_SEC or 2700) then
				env.hourlyTelemetry = T.buildTelemetry(false)
			end
		end
		return U.enc(env), nil, sig
	end

	G.Telemetry = T
	return T
end

-- >>> module: network/sync.lua
_G.BlueHiveSync._mods["network/sync"] = function()
	-- network/sync.lua — POST /api/ingest, Send Test Graph, and Save Local .json.
	local G = _G.BlueHiveSync
	local U = G.Util
	local Env = G.Env
	local ST = G.State
	local cfg = G.Config
	local LP = G.Account.LP
	local BADGE = G.Account.BADGE
	local T = G.Telemetry

	local N = {}

	local function syncInputs()
		local UI = G.UI
		local curUrl = U.trim(cfg.url)
		cfg.url = curUrl ~= "" and curUrl or G.Const.DEFAULT_URL
		if UI.keyIn then
			local nextKey = U.trim(UI.keyIn.Get())
			cfg.apiKey = nextKey
			cfg.keys[G.Account.UID] = nextKey
		end
		if UI.hookIn then
			cfg.webhooks[G.Account.UID] = U.trim(UI.hookIn.Get())
		end
		G.SaveConfig()
	end

	local function setSetupStatus(msg, col)
		if G.UI.setupStat then
			G.UI.setupStat.Set(msg, col or G.Theme.C.Txt)
		end
	end

	local function setSyncButtons(busy)
		local UI = G.UI
		if UI.sendBtn then
			UI.sendBtn.SetText(busy and "Sending Hive..." or "Send Hive Snapshot")
		end
		if UI.connectBtn then
			UI.connectBtn.SetText(busy and "Syncing..." or "Save & Sync Hive")
		end
	end

	local function logSync(actionType, msg)
		if G.Monitor and G.Monitor.Logger then
			pcall(G.Monitor.Logger.Log, actionType, msg)
		end
		if G.UI and type(G.UI.UpdateLogs) == "function" then
			pcall(G.UI.UpdateLogs)
		end
	end

	function N.setStatus(msg, col, toastKind)
		if G.UI.stat then
			G.UI.stat.Set(msg, col or G.Theme.C.Txt)
		end
		setSetupStatus(msg, col)
		if toastKind and G.Notify then
			G.Notify("Blue Hive Sync", msg, toastKind)
		end
	end

	function N.doSync(reason)
		if ST.sending or not ST.alive then
			return
		end
		syncInputs()

		local C = G.Theme.C
		local UI = G.UI
		local url = U.trim(cfg.url)
		local key = G.GetKey()
		if url == "" or key == "" then
			N.setStatus("Paste your API Key in Config", C.Gold, "warn")
			local targetTab = UI.cfgTab or UI.setTab
			if targetTab then
				targetTab.Select()
			end
			return
		end
		if not Env.httpReq then
			N.setStatus("Executor lacks request() API", C.Red, "err")
			return
		end

		local isHourlyAuto = (reason == "auto")
		local reasonHeader = "hourly-auto-sync"
		if reason == "manual" then
			reasonHeader = "manual-hive"
		elseif reason == "boot" then
			reasonHeader = "boot-hive"
		end
		ST.sending = true
		setSyncButtons(true)
		if isHourlyAuto then
			N.setStatus("Auto-syncing hourly graph...", C.Sky)
		else
			N.setStatus("Sending hive snapshot...", C.Sky)
		end

		-- Strict separation:
		--   * "manual" and "boot" ALWAYS upload a full snapshot ONLY (never a partial graph,
		--     never resetting G.Buffer or pushing ST.nextAt).
		--   * Scheduled hourly "auto" attaches StatMonitor telemetry (requires >= MIN_GRAPH_SEC),
		--     and uploads a full snapshot only on first snap, every SNAP_SEC (4h), or structural change.
		local nowSec = os.time()
		local needFull = true
		local sig = ""
		if isHourlyAuto then
			needFull = (ST.lastSnapAt == 0) or ((nowSec - ST.lastSnapAt) >= (G.Const.SNAP_SEC or 14400))
			if not needFull then
				local cached = G.Readers.Stats.readCache()
				if cached then
					sig = T.computeStructuralSig(cached)
					if sig ~= ST.lastSnapSig then
						needFull = true
					end
				else
					needFull = true
				end
			end
		end

		local body, err
		local isTeleOnly = false
		if not isHourlyAuto then
			body, err, sig = T.buildPayload(false)
		elseif needFull then
			body, err, sig = T.buildPayload(true)
		else
			body, err = T.buildTelemetryOnlyPayload()
			if body then
				isTeleOnly = true
			else
				-- Fallback cleanly if telemetry buffer has < MIN_GRAPH_SEC samples
				body, err, sig = T.buildPayload(false)
				needFull = true
			end
		end
		if not body then
			ST.sending = false
			setSyncButtons(false)
			N.setStatus("Read failed: " .. tostring(err), C.Red, "err")
			return
		end

		local ok = false
		local msg = "Network error"
		local col = C.Red
		local kind = "err"
		local waits = { 0, 5, 15 }

		for i = 1, #waits do
			if not ST.alive then
				break
			end
			local w = waits[i]
			if w > 0 then
				local jitter = math.random(0, 3)
				local delaySec = w + jitter
				N.setStatus("Retry " .. i .. "/3 in " .. delaySec .. "s...", C.Gold)
				Env.tWait(delaySec)
			end

			local okC, res = pcall(Env.httpReq, {
				Url = url,
				Method = "POST",
				Headers = {
					["Content-Type"] = "application/json",
					["X-BSS-Key"] = key,
					["X-BSS-Reason"] = reasonHeader,
				},
				Body = body,
			})

			if not okC or type(res) ~= "table" then
				msg = "Network/request failed"
			else
				local code = tonumber(res.StatusCode or res.statusCode or res.Status or 0) or 0
				local p = U.dec(res.Body or res.body or "")
				if code == 200 or code == 208 then
					ok = true
					-- graphNumber = per-account sequential number; graphLogId = global row id fallback
					local gid = p and (p.graphNumber or p.graphLogId)
					local dok = p and p.discordSent
					local dcSuffix = dok and " -> DC" or ""
					if isTeleOnly then
						msg = (code == 208 and "Graph up to date" or ("Graph #" .. tostring(gid or "?") .. " saved")) .. dcSuffix
						col = code == 208 and C.Sky or C.Grn
						kind = code == 208 and "info" or "ok"
					elseif code == 208 then
						if gid then
							msg = "Up to date · G#" .. tostring(gid) .. dcSuffix
						else
							msg = "Up to date (208)"
						end
						col = C.Sky
						kind = "info"
					else
						local ch = (p and tonumber(p.changes)) or 0
						local gSuffix = gid and (" · G#" .. tostring(gid)) or ""
						msg = string.format("Synced · %d chg%s%s", ch, gSuffix, dcSuffix)
						col = C.Grn
						kind = "ok"
					end
					if UI.hStat then
						if p and p.discordError then
							UI.hStat.Set("Discord err: " .. tostring(p.discordError):sub(1, 56), C.Red)
						elseif dok then
							UI.hStat.Set("Last graph posted to Discord!", C.Grn)
						end
					end
					if p and p.registeredAccount and G.Notify then
						G.Notify("Account Linked", "Linked " .. LP.Name .. " to your Blue Hive account!", "ok")
					end
					break
				elseif code == 401 then
					msg = "Invalid/regenerated API key (401)"
					ST.nextAt = os.time() + G.Const.SYNC_SEC
					break
				elseif code == 403 then
					msg = tostring((p and p.error) or "Account limit reached (403)"):sub(1, 44)
					ST.nextAt = os.time() + G.Const.SYNC_SEC
					break
				elseif code == 413 or code == 422 then
					msg = tostring((p and p.error) or ("HTTP " .. code)):sub(1, 44)
					break
				elseif code >= 500 then
					msg = "Server error (" .. code .. ")"
				else
					msg = "HTTP " .. code
					break
				end
			end
		end

		if ok then
			local doneAt = os.time()
			ST.lastSentAt = doneAt
			ST.lastSent = os.date("%H:%M", doneAt)
			ST.failStreak = 0
			if needFull and not isTeleOnly then
				ST.lastSnapAt = doneAt
				if sig ~= "" then
					ST.lastSnapSig = sig
				end
			end
			local step = G.Const.SYNC_SEC
			if isHourlyAuto then
				local nextT = tonumber(ST.nextAt) or ((tonumber(ST.anchorAt) or doneAt) + step)
				while nextT <= doneAt do
					nextT = nextT + step
				end
				ST.nextAt = nextT
				if G.Buffer and (isTeleOnly or (doneAt - G.Buffer.windowStart) >= (G.Const.MIN_GRAPH_SEC or 2700)) then
					local endSnap = type(T.getLastEndSnap) == "function" and T.getLastEndSnap() or nil
					T.resetBuf(true, endSnap)
				end
			else
				if not ST.nextAt or ST.nextAt <= doneAt then
					local anchor = tonumber(ST.anchorAt) or doneAt
					ST.anchorAt = anchor
					local nextT = anchor + step
					while nextT <= doneAt do
						nextT = nextT + step
					end
					ST.nextAt = nextT
				end
			end
		elseif isHourlyAuto and msg ~= "Invalid/regenerated API key (401)" and ST.nextAt <= os.time() then
			ST.failStreak = (ST.failStreak or 0) + 1
			local backoff = 900 * (2 ^ math.min(ST.failStreak - 1, 2))
			if backoff > 3600 then
				backoff = 3600
			end
			ST.nextAt = os.time() + backoff
		end

		pcall(G.SaveRuntimeState)

		ST.sending = false
		setSyncButtons(false)
		logSync(ok and "Sync" or "Error", string.format("[%s] %s", reasonHeader, msg))
		local showToast = (reason == "manual" or not ok)
		N.setStatus(msg, col, showToast and kind or nil)
		if G.UI.UpdateLabels then
			G.UI.UpdateLabels()
		end
	end

	function N.doTest()
		if ST.testing or not ST.alive then
			return
		end
		syncInputs()

		local C = G.Theme.C
		local UI = G.UI
		local url = U.trim(cfg.url)
		local key = G.GetKey()
		if url == "" or key == "" then
			if UI.hStat then
				UI.hStat.Set("Paste your API Key in Config first.", C.Gold)
			end
			if G.Notify then
				G.Notify("Config Required", "Paste your API Key in the Config tab.", "warn")
			end
			local targetTab = UI.cfgTab or UI.setTab
			if targetTab then
				targetTab.Select()
			end
			return
		end
		if not Env.httpReq then
			if UI.hStat then
				UI.hStat.Set("Executor lacks request() API.", C.Red)
			end
			return
		end

		ST.testing = true
		if UI.testBtn then
			UI.testBtn.SetText("Rendering & Sending...")
		end
		if UI.hStat then
			UI.hStat.Set("Rendering StatMonitor PNG...", C.Sky)
		end

		local pl = {
			action = "test_graph",
			accountUserId = LP.UserId,
			username = LP.Name,
			accountLabel = BADGE,
			executor = U.exec(),
		}
		local h = G.GetWebhook()
		if h ~= "" then
			pl.discordWebhook = h
		end
		if G.Buffer and (os.time() - G.Buffer.windowStart >= 120) then
			pl.hourlyTelemetry = T.buildTelemetry(true)
		end

		local okC, res = pcall(Env.httpReq, {
			Url = url,
			Method = "POST",
			Headers = {
				["Content-Type"] = "application/json",
				["X-BSS-Key"] = key,
			},
			Body = U.enc(pl),
		})

		ST.testing = false
		if UI.testBtn then
			UI.testBtn.SetText("Send Test Graph")
		end

		if not okC or type(res) ~= "table" then
			if UI.hStat then
				UI.hStat.Set("Request failed.", C.Red)
			end
			if G.Notify then
				G.Notify("Test Graph Failed", "Network error.", "err")
			end
			return
		end

		local code = tonumber(res.StatusCode or res.statusCode or res.Status or 0) or 0
		local p = U.dec(res.Body or res.body or "")
		if code == 200 and p and p.discordSent then
			local mode = p.usedSample and "sample" or "live"
			local sizeStr = ""
			if p.imageBytes then
				sizeStr = string.format(" (%d KB)", math.floor(p.imageBytes / 1024))
			end
			local label = mode .. sizeStr
			if UI.hStat then
				UI.hStat.Set("Sent " .. label .. " to Discord!", C.Grn)
			end
			if G.Notify then
				G.Notify("Test Graph Sent", "Check Discord for the " .. label .. " PNG.", "ok")
			end
		else
			local e = tostring((p and p.error) or ("HTTP " .. code))
			if UI.hStat then
				UI.hStat.Set("Failed: " .. e:sub(1, 58), C.Red)
			end
			if G.Notify then
				G.Notify("Test Graph Failed", e, "err")
			end
		end
	end

	function N.doLocal()
		local C = G.Theme.C
		if type(writefile) ~= "function" then
			N.setStatus("Executor lacks writefile()", C.Red, "err")
			return
		end
		local b, err = T.buildPayload(false)
		if not b then
			N.setStatus("Save failed: " .. tostring(err), C.Red, "err")
			return
		end
		local name = "atlas_snapshot_" .. os.date("%Y%m%d-%H%M%S") .. ".json"
		local ok = pcall(writefile, name, b)
		if ok then
			N.setStatus("Saved " .. name, C.Grn, "ok")
		else
			N.setStatus("writefile failed", C.Red, "err")
		end
	end

	G.Network = N
	return N
end

-- >>> module: monitor/logger.lua
_G.BlueHiveSync._mods["monitor/logger"] = function()
	-- monitor/logger.lua — Centralized level-filtered Monitor logger with 100-entry ring buffer.
	local G = _G.BlueHiveSync

	local Logger = {}

	Logger.LEVELS = {
		DEBUG = 1,
		INFO = 2,
		WARN = 3,
		ERROR = 4,
		CRITICAL = 5,
		NONE = 6,
	}

	local LEVEL_NAMES = {}
	for name, num in pairs(Logger.LEVELS) do
		LEVEL_NAMES[num] = name
	end

	local ACTION_LEVEL = {
		Scan = 1,
		Start = 2,
		Stop = 2,
		Info = 2,
		Sync = 2,
		Pass = 2,
		Skip = 2,
		PlayerJoin = 2,
		PlayerLeave = 2,
		Ban = 3,
		BanVerified = 3,
		Mobile = 3,
		BanFailed = 4,
		Error = 4,
	}

	Logger.ConsoleLevel = Logger.LEVELS.WARN
	Logger.Buffer = {}
	Logger.MaxBuffer = 100
	Logger.Listeners = {}

	function Logger.Init()
		local m = G.Config and G.Config.monitor
		if m and type(m.logLevel) == "string" then
			local lvl = Logger.LEVELS[string.upper(m.logLevel)]
			if lvl then
				Logger.ConsoleLevel = lvl
			end
		end
		return Logger
	end

	function Logger.SetLevel(levelNameOrNum)
		if type(levelNameOrNum) == "string" then
			local lvl = Logger.LEVELS[string.upper(levelNameOrNum)]
			if lvl then
				Logger.ConsoleLevel = lvl
			end
		elseif type(levelNameOrNum) == "number" then
			Logger.ConsoleLevel = levelNameOrNum
		end
	end

	function Logger.OnLog(callback)
		if type(callback) == "function" then
			Logger.Listeners[#Logger.Listeners + 1] = callback
		end
	end

	function Logger.Log(actionType, message)
		local level = ACTION_LEVEL[actionType] or Logger.LEVELS.INFO
		local msg = tostring(message or "")

		local entry = {
			time = os.date("%H:%M:%S"),
			type = tostring(actionType or "Info"),
			level = level,
			levelName = LEVEL_NAMES[level] or "INFO",
			message = msg,
		}

		table.insert(Logger.Buffer, 1, entry)
		while #Logger.Buffer > Logger.MaxBuffer do
			table.remove(Logger.Buffer)
		end

		if level >= Logger.ConsoleLevel then
			local prefix = (actionType == "Sync") and "[HiveMind]" or "[HiveMind Monitor]"
			if level >= Logger.LEVELS.ERROR then
				warn(prefix, "✗", msg)
			elseif level >= Logger.LEVELS.WARN then
				warn(prefix, msg)
			else
				print(prefix, msg)
			end
		end

		for i = 1, #Logger.Listeners do
			pcall(Logger.Listeners[i], entry)
		end
	end

	function Logger.Debug(message)
		Logger.Log("Scan", message)
	end

	function Logger.Info(message)
		Logger.Log("Info", message)
	end

	function Logger.Warn(message)
		Logger.Log("Ban", message)
	end

	function Logger.Error(message)
		Logger.Log("Error", message)
	end

	function Logger.GetAll()
		return Logger.Buffer
	end

	function Logger.GetByLevel(minLevel)
		if type(minLevel) == "string" then
			minLevel = Logger.LEVELS[string.upper(minLevel)] or 1
		end
		local filtered = {}
		for i = 1, #Logger.Buffer do
			local entry = Logger.Buffer[i]
			if entry.level >= minLevel then
				filtered[#filtered + 1] = entry
			end
		end
		return filtered
	end

	function Logger.GetRecent(count)
		local n = math.min(count or 20, #Logger.Buffer)
		local recent = {}
		for i = 1, n do
			recent[i] = Logger.Buffer[i]
		end
		return recent
	end

	function Logger.Clear()
		Logger.Buffer = {}
	end

	G.Monitor.Logger = Logger
	return Logger
end

-- >>> module: monitor/scanner.lua
_G.BlueHiveSync._mods["monitor/scanner"] = function()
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
end

-- >>> module: monitor/chat.lua
_G.BlueHiveSync._mods["monitor/chat"] = function()
	-- monitor/chat.lua — Unified TextChatService + ExperienceChat fallback sender (zero platform split).
	local G = _G.BlueHiveSync
	local CoreGui = G.Services.CoreGui
	local Env = G.Env

	local Chat = {}

	local commandQueue = {}
	local isProcessingQueue = false
	local QUEUE_DELAY = 1
	local lastModCmdAt = 0

	local function getTextChatChannel()
		local ch = nil
		pcall(function()
			local tcs = game:GetService("TextChatService")
			if tcs and tcs.ChatVersion == Enum.ChatVersion.TextChatService then
				local channels = tcs:FindFirstChild("TextChannels")
				if channels then
					ch = channels:FindFirstChild("RBXGeneral")
					if not ch then
						local kids = channels:GetChildren()
						for i = 1, #kids do
							local k = kids[i]
							if k:IsA("TextChannel") then
								ch = k
								break
							end
						end
					end
				end
			end
		end)
		return ch
	end

	local function sendViaTextChatService(message)
		local channel = getTextChatChannel()
		if not channel then
			return false, "TextChatService unavailable"
		end

		local done = false
		local okSend = false
		local errMsg = nil

		Env.tSpawn(function()
			local ok, err = pcall(function()
				channel:SendAsync(message)
			end)
			okSend = ok
			errMsg = err
			done = true
		end)

		-- Registered TextChatCommands (like /kick or /ban) can sink SendAsync and leave it yielded;
		-- treat a 2.0s yield without error as sent so the queue never deadlocks.
		local waitStart = os.clock()
		while not done and (os.clock() - waitStart) < 2.0 do
			Env.tWait(0.05)
		end

		if not done then
			return true, "TextChatService (cmd)"
		end
		if okSend then
			return true, "TextChatService"
		end
		return false, tostring(errMsg or "SendAsync failed")
	end

	local function getChatInputBox()
		local chatInput = nil
		pcall(function()
			local expChat = CoreGui:FindFirstChild("ExperienceChat")
			if expChat then
				local descs = expChat:GetDescendants()
				for i = 1, #descs do
					local desc = descs[i]
					if desc:IsA("TextBox") and desc.Name == "TextBox" then
						chatInput = desc
						break
					end
				end
			end
		end)
		return chatInput
	end

	local function sendViaVirtualInput(message)
		local okVim, VirtualInputManager = pcall(function()
			return game:GetService("VirtualInputManager")
		end)
		if not okVim or not VirtualInputManager then
			return false, "VirtualInputManager unavailable"
		end

		local chatInput = getChatInputBox()
		if not chatInput or not chatInput.Visible then
			pcall(function()
				VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Slash, false, game)
				Env.tWait(0.05)
				VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Slash, false, game)
			end)
			Env.tWait(0.25)
			chatInput = getChatInputBox()
		end
		if not chatInput then
			return false, "Chat input not found"
		end

		local submitted = false
		local success, err = pcall(function()
			chatInput:CaptureFocus()
			Env.tWait(0.15)
			chatInput.Text = message
			Env.tWait(0.15)
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
			Env.tWait(0.05)
			VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
			Env.tWait(0.15)

			-- Slash-command autocomplete guard: if "/" popup consumed the first Enter, confirm again.
			if chatInput.Text ~= "" then
				VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
				Env.tWait(0.05)
				VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
				pcall(function()
					chatInput:ReleaseFocus(true)
				end)
				Env.tWait(0.15)
			end

			if chatInput.Text == "" or chatInput.Text ~= message then
				submitted = true
			else
				chatInput.Text = ""
			end
		end)

		if not success then
			return false, tostring(err)
		end
		if submitted then
			return true, "ExperienceChat"
		end
		return false, "Chat box did not submit"
	end

	local function processQueue()
		if isProcessingQueue then
			return
		end
		isProcessingQueue = true

		while #commandQueue > 0 do
			local item = table.remove(commandQueue, 1)
			local success, methodOrErr = sendViaTextChatService(item.message)
			if not success then
				success, methodOrErr = sendViaVirtualInput(item.message)
			end
			if item.callback then
				item.callback(success, methodOrErr)
			end
			if #commandQueue > 0 then
				Env.tWait(QUEUE_DELAY)
			end
		end

		isProcessingQueue = false
	end

	local function copyToClipboard(message)
		if type(setclipboard) ~= "function" then
			return false, "setclipboard not available"
		end
		local success, err = pcall(function()
			setclipboard(message)
		end)
		return success, err
	end

	local function prefillChatInput(message)
		local chatInput = getChatInputBox()
		if not chatInput then
			return false, "Chat input not found"
		end
		local success, err = pcall(function()
			chatInput:CaptureFocus()
			Env.tWait(0.1)
			chatInput.Text = message
		end)
		return success, err
	end

	local function waitModCooldown()
		if lastModCmdAt > 0 then
			local cooldown = (G.Config and G.Config.monitor and G.Config.monitor.banCooldown) or 5
			local elapsed = os.clock() - lastModCmdAt
			local waitLeft = cooldown - elapsed
			if waitLeft > 0 then
				Env.tWait(waitLeft)
			end
		end
		lastModCmdAt = os.clock()
	end

	function Chat.SendMessage(message)
		local result = { done = false, success = false, info = nil }

		commandQueue[#commandQueue + 1] = {
			message = tostring(message or ""),
			callback = function(success, info)
				result.success = success
				result.info = info
				result.done = true
			end,
		}

		if not isProcessingQueue then
			Env.tSpawn(processQueue)
		end

		while not result.done do
			Env.tWait(0.05)
		end

		if result.success then
			return true, tostring(result.info or "TextChatService")
		end
		return false, "Send failed: " .. tostring(result.info)
	end

	function Chat.SendKickCommand(username)
		waitModCooldown()
		return Chat.SendMessage("/kick " .. tostring(username or ""))
	end

	function Chat.SendBanCommand(username)
		waitModCooldown()
		return Chat.SendMessage("/ban " .. tostring(username or ""))
	end

	function Chat.CopyKickCommand(username)
		return copyToClipboard("/kick " .. tostring(username or ""))
	end

	function Chat.CopyBanCommand(username)
		return copyToClipboard("/ban " .. tostring(username or ""))
	end

	function Chat.PrefillKickCommand(username)
		return prefillChatInput("/kick " .. tostring(username or ""))
	end

	function Chat.SendTestMessage()
		return Chat.SendMessage("HiveMind Monitor: Chat test!")
	end

	function Chat.IsAvailable()
		if getTextChatChannel() then
			return true, "TextChatService"
		end
		if getChatInputBox() then
			return true, "ExperienceChat"
		end
		return false, "Chat unavailable"
	end

	-- Thin compatibility stubs (platform split removed in v2.2.2)
	function Chat.IsMobile()
		return false
	end

	function Chat.GetPlatform()
		return "Unified"
	end

	G.Monitor.Chat = Chat
	return Chat
end

-- >>> module: monitor/webhook.lua
_G.BlueHiveSync._mods["monitor/webhook"] = function()
	-- monitor/webhook.lua — Dedicated Discord webhook HTTP sender & zero-emoji embeds for VIP Server Monitor.
	local G = _G.BlueHiveSync
	local Env = G.Env
	local U = G.Util
	local LP = G.Account.LP

	local Webhook = {}

	-- Semantic palette aligned with Blue Hive / HiveMind DESIGN.md (keeps legacy aliases).
	Webhook.COLORS = {
		RED = 0xED4245,
		ROSE = 0xF06870,
		GREEN = 0x3EC98F,
		AMBER = 0xF0A83A,
		ORANGE = 0xF0A83A,
		GOLD = 0xF5B942,
		YELLOW = 0xF5B942,
		SKY = 0x56B2FF,
		BLUE = 0x56B2FF,
		SLATE = 0x4B5563,
		DARK = 0x4B5563,
	}

	local function iconUrl(slug)
		local m = G.Config and G.Config.monitor
		local customBase = m and type(m.iconBaseUrl) == "string" and U.trim(m.iconBaseUrl) or ""
		local base = (customBase ~= "" and string.match(customBase, "^https://"))
			and customBase
			or ((G.Const and G.Const.ICON_BASE_URL) or "https://raw.githubusercontent.com/roja-projects-only/HiveMind/main/assets/icons")
		base = string.gsub(base, "/+$", "")
		local ver = (G.Const and G.Const.ICON_VERSION) or "1"
		return base .. "/" .. slug .. ".png?v=" .. tostring(ver)
	end

	-- Uploaded custom Discord server emojis (always on, zero standard Unicode emojis).
	local E = {
		players = "<:hm_players:1587730502897377433>",
		hive = "<:hm_hive:1587730486166560778>",
		req = "<:hm_req:1587730505590112257>",
		ping = "<:hm_ping:1587730500553015426>",
		fps = "<:hm_fps:1587730483201056828>",
		uptime = "<:hm_uptime:1587730514826236086>",
		mobile = "<:hm_mobile:1587730495737700423>",
		desktop = "<:hm_desktop:1587730524514942987>",
		link = "<:hm_link:1587730491191206049>",
		settings = "<:hm_settings:1587730509788745821>",
		check = "<:hm_check:1587730521482338395>",
	}

	local function emoji(key)
		local val = E[key]
		if val then
			return val .. " "
		end
		return ""
	end

	local function fieldTitle(label, emojiKey)
		return emoji(emojiKey) .. label
	end

	local function formatPlaytime(seconds)
		if not seconds then
			return "--"
		end
		local h = math.floor(seconds / 3600)
		local m = math.floor((seconds % 3600) / 60)
		local s = seconds % 60
		if h > 0 then
			return string.format("%dh %dm %ds", h, m, s)
		elseif m > 0 then
			return string.format("%dm %ds", m, s)
		else
			return string.format("%ds", s)
		end
	end

	local function makeAuthor(label, iconSlug)
		return {
			name = label,
			icon_url = iconUrl(iconSlug),
		}
	end

	local function configureLinkField()
		local id = U.trim((G.Config and G.Config.monitor and G.Config.monitor.vipServerId) or "")
		if id ~= "" and string.match(id, "^%d+$") then
			return {
				name = fieldTitle("Private Server", "link"),
				value = "[Open Private Server Configure](https://www.roblox.com/private-server/configure/" .. id .. ")",
				inline = false,
			}
		end
		return nil
	end

	function Webhook.Send(embeds, content)
		if not G.IsMonitorWebhookConfigured() then
			return false, "Monitor webhook disabled or URL not set"
		end
		if not Env.httpReq then
			return false, "Executor lacks request() API"
		end

		local url = U.trim(G.Config.monitor.webhookUrl)
		local brandIcon = iconUrl("brand-hivemind")
		local data = {
			username = "HiveMind Monitor",
			avatar_url = brandIcon,
		}

		if embeds ~= nil then
			local list = embeds
			if type(embeds) == "table" and (embeds.title or embeds.description or embeds.author) then
				list = { embeds }
			end
			local version = (G.Const and G.Const.VERSION) or "2.2.3"
			local hostName = (LP and LP.Name) or "Host"
			for i = 1, #list do
				local embed = list[i]
				embed.timestamp = embed.timestamp or os.date("!%Y-%m-%dT%H:%M:%SZ")
				if not embed.footer then
					embed.footer = {
						text = "HiveMind Monitor v" .. version .. " · Host: " .. hostName,
						icon_url = brandIcon,
					}
				elseif embed.footer.icon_url == nil then
					embed.footer.icon_url = brandIcon
				end
			end
			data.embeds = U.arr(list)
		end
		if type(content) == "string" and content ~= "" then
			data.content = content
		end
		if data.embeds == nil and data.content == nil then
			return false, "Empty webhook payload"
		end

		local ok, res = pcall(Env.httpReq, {
			Url = url,
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = U.enc(data),
		})

		if not ok then
			return false, tostring(res)
		end
		if type(res) == "table" then
			local code = tonumber(res.StatusCode or res.statusCode or res.Status or 0) or 0
			if code >= 400 then
				return false, "HTTP " .. tostring(code)
			end
		end
		return true, "Webhook sent"
	end

	function Webhook.SendPlayerJoinNotification(playerName, playerCount, maxPlayers)
		local m = G.Config.monitor
		local embed = {
			author = makeAuthor("PLAYER JOINED", "mon-join"),
			title = tostring(playerName),
			color = Webhook.COLORS.SKY,
			description = "Entered the VIP server and entered hive scan grace period.",
			fields = U.arr({
				{
					name = fieldTitle("Server", "players"),
					value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6),
					inline = true,
				},
				{
					name = fieldTitle("Grace Period", "uptime"),
					value = string.format("`%ds`", m.gracePeriod or 20),
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendPlayerLeaveNotification(playerName, playerCount, maxPlayers, playtimeSeconds)
		local embed = {
			author = makeAuthor("PLAYER LEFT", "mon-leave"),
			title = tostring(playerName),
			color = Webhook.COLORS.SLATE,
			description = "Disconnected from the VIP server.",
			fields = U.arr({
				{
					name = fieldTitle("Server", "players"),
					value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6),
					inline = true,
				},
				{
					name = fieldTitle("Session", "uptime"),
					value = "`" .. formatPlaytime(playtimeSeconds) .. "`",
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendBanNotification(playerName, hiveData, checkResult, useBan, escalated)
		local m = G.Config.monitor
		local isBan = (useBan == true) or (not m.useKick)
		local isEsc = (escalated == true)

		local authorLabel
		local authorIcon
		local color
		local description
		if m.dryRun then
			authorLabel = isBan and "DRY RUN · WOULD BAN" or "DRY RUN · WOULD KICK"
			authorIcon = "mon-dryrun"
			color = Webhook.COLORS.GOLD
			description = string.format(
				"Would **%s** this player for failing hive requirements. Dry Run is active — no command was sent.",
				isBan and "ban" or "kick"
			)
		elseif isEsc then
			authorLabel = "REJOIN BAN · ESCALATED"
			authorIcon = "mon-ban"
			color = Webhook.COLORS.RED
			description = "Rejoined after a previous kick and was escalated to `/ban`."
		elseif isBan then
			authorLabel = "PLAYER BANNED"
			authorIcon = "mon-ban"
			color = Webhook.COLORS.RED
			description = "Banned for not meeting VIP server hive requirements."
		else
			authorLabel = "PLAYER KICKED"
			authorIcon = "mon-kick"
			color = Webhook.COLORS.AMBER
			local suffix = m.banOnRejoin and " Rejoining will escalate to `/ban`." or ""
			description = "Kicked for not meeting VIP server hive requirements." .. suffix
		end

		local fields = {}
		if hiveData then
			fields[#fields + 1] = {
				name = fieldTitle("Bees", "hive"),
				value = string.format("`%d`", hiveData.totalBees or 0),
				inline = true,
			}
			fields[#fields + 1] = {
				name = "Gifted",
				value = string.format("`%d`", hiveData.giftedCount or 0),
				inline = true,
			}
			fields[#fields + 1] = {
				name = "Avg Level",
				value = string.format("`%.1f`", hiveData.avgLevel or 0),
				inline = true,
			}
		end
		if checkResult then
			local pct = (checkResult.percentAtLevel or 0) * 100
			local reqPct = (m.requiredPercent or 0.80) * 100
			fields[#fields + 1] = {
				name = fieldTitle("Requirement Check", "req"),
				value = string.format("`%.0f%%` at LVL %d+ — required `%.0f%%`", pct, m.minimumLevel or 17, reqPct),
				inline = false,
			}
		end

		local embed = {
			author = makeAuthor(authorLabel, authorIcon),
			title = tostring(playerName),
			color = color,
			description = description,
		}
		if #fields > 0 then
			embed.fields = U.arr(fields)
		end
		return Webhook.Send(embed)
	end

	function Webhook.SendLowestStatsKickNotification(playerName, hiveData, checkResult)
		local m = G.Config.monitor
		local fields = {}
		if hiveData then
			fields[#fields + 1] = {
				name = fieldTitle("Avg Level", "hive"),
				value = string.format("`%.1f`", hiveData.avgLevel or 0),
				inline = true,
			}
			fields[#fields + 1] = {
				name = "Bees",
				value = string.format("`%d`", hiveData.totalBees or 0),
				inline = true,
			}
			fields[#fields + 1] = {
				name = "Gifted",
				value = string.format("`%d`", hiveData.giftedCount or 0),
				inline = true,
			}
		end
		if checkResult then
			local pct = (checkResult.percentAtLevel or 0) * 100
			fields[#fields + 1] = {
				name = fieldTitle("Requirement Check", "req"),
				value = string.format("`%.0f%%` at LVL %d+", pct, m.minimumLevel or 17),
				inline = false,
			}
		end

		local embed = {
			author = makeAuthor("KICKED · LOWEST STATS", "mon-kick"),
			title = tostring(playerName),
			color = Webhook.COLORS.AMBER,
			description = "Removed via **Kick Lowest Stats** (no rejoin ban recorded).",
		}
		if #fields > 0 then
			embed.fields = U.arr(fields)
		end
		return Webhook.Send(embed)
	end

	function Webhook.SendMobileBanNotification(playerName, hiveData, checkResult, forceBan)
		local m = G.Config.monitor
		local useBan = (forceBan == true) or (not m.useKick)
		local command = (useBan and "/ban " or "/kick ") .. tostring(playerName)
		local isEsc = (forceBan == true)

		local desc = isEsc
			and string.format("**%s** rejoined after a kick and auto-ban failed. Run the command below manually.", tostring(playerName))
			or string.format("Auto-removal failed for **%s**. Run the command below manually.", tostring(playerName))

		local fields = {
			{
				name = fieldTitle("Mobile (Tap to Copy)", "mobile"),
				value = "`" .. command .. "`",
				inline = false,
			},
			{
				name = fieldTitle("Desktop (Copy Block)", "desktop"),
				value = "```\n" .. command .. "\n```",
				inline = false,
			},
		}

		if hiveData then
			fields[#fields + 1] = {
				name = fieldTitle("Hive Overview", "hive"),
				value = string.format(
					"`%d bees` · `%d gifted` · `Avg %.1f`",
					hiveData.totalBees or 0,
					hiveData.giftedCount or 0,
					hiveData.avgLevel or 0
				),
				inline = true,
			}
		end
		if checkResult then
			local pct = (checkResult.percentAtLevel or 0) * 100
			local reqPct = (m.requiredPercent or 0.80) * 100
			fields[#fields + 1] = {
				name = fieldTitle("Requirement", "req"),
				value = string.format("`%.0f%%` at LVL %d+ (need `%.0f%%`)", pct, m.minimumLevel or 17, reqPct),
				inline = true,
			}
		end

		local embed = {
			author = m.dryRun
				and makeAuthor("DRY RUN · MANUAL ACTION", "mon-dryrun")
				or makeAuthor("ACTION REQUIRED · MANUAL REMOVAL", "mon-alert"),
			title = isEsc
				and ("Ban " .. tostring(playerName) .. " (Rejoined)")
				or ("Remove " .. tostring(playerName)),
			color = m.dryRun and Webhook.COLORS.GOLD or Webhook.COLORS.RED,
			description = desc,
			fields = U.arr(fields),
		}

		local content = nil
		local uid = U.trim(m.discordUserId)
		if uid ~= "" then
			content = "<@" .. uid .. ">"
		end

		return Webhook.Send(embed, content)
	end

	function Webhook.SendStartNotification()
		local m = G.Config.monitor
		local embed = {
			author = makeAuthor("MONITOR ACTIVE", "mon-start"),
			title = "VIP Server Monitor Started",
			color = Webhook.COLORS.GREEN,
			description = "HiveMind is now scanning players against your configured hive rules.",
			fields = U.arr({
				{
					name = fieldTitle("Requirement", "req"),
					value = string.format("`LVL %d+` · `%.0f%% min`", m.minimumLevel or 17, (m.requiredPercent or 0.80) * 100),
					inline = true,
				},
				{
					name = fieldTitle("Enforcement", "settings"),
					value = string.format(
						"`%s` · Rejoin Ban: `%s`\nDry Run: `%s`",
						m.useKick and "/kick" or "/ban",
						m.banOnRejoin and "On" or "Off",
						m.dryRun and "On" or "Off"
					),
					inline = true,
				},
				{
					name = fieldTitle("Timing", "uptime"),
					value = string.format(
						"Scan `%ds` · Grace `%ds`\nTimeout `%ds`",
						m.checkInterval or 30,
						m.gracePeriod or 20,
						m.scanTimeout or 100
					),
					inline = true,
				},
				{
					name = fieldTitle("Whitelist", "players"),
					value = string.format("`%d player(s)`", #(m.whitelist or {})),
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendStopNotification()
		local embed = {
			author = makeAuthor("MONITOR PAUSED", "mon-stop"),
			title = "VIP Server Monitor Stopped",
			color = Webhook.COLORS.ROSE,
			description = "Automatic hive scans and enforcement have been paused.",
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendPlayerPassedNotification(playerName, hiveData, checkResult)
		local m = G.Config.monitor
		local embed = {
			author = makeAuthor("HIVE VERIFIED", "mon-pass"),
			title = tostring(playerName),
			color = Webhook.COLORS.GREEN,
			description = emoji("check") .. "Meets all configured VIP server hive requirements.",
			fields = U.arr({
				{
					name = fieldTitle("Compliance", "req"),
					value = string.format("`%.0f%%` at LVL %d+", (checkResult and checkResult.percentAtLevel or 0) * 100, m.minimumLevel or 17),
					inline = true,
				},
				{
					name = fieldTitle("Avg Level", "hive"),
					value = string.format("`%.1f`", hiveData and hiveData.avgLevel or 0),
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendScanTimeoutNotification(playerName, elapsedSeconds)
		local embed = {
			author = makeAuthor("SCAN TIMEOUT", "mon-timeout"),
			title = tostring(playerName) .. " — Kicked",
			color = Webhook.COLORS.AMBER,
			description = "Removed because no hive data could be detected within the timeout window.",
			fields = U.arr({
				{
					name = "Reason",
					value = "`No hive data detected`",
					inline = true,
				},
				{
					name = "Missing For",
					value = string.format("`%ds`", elapsedSeconds or 0),
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendKickConfirmedNotification(playerName, elapsedSeconds, wasBan)
		local embed = {
			author = makeAuthor(
				"TIMEOUT REMOVAL CONFIRMED",
				wasBan and "mon-ban" or "mon-timeout"
			),
			title = tostring(playerName) .. " — Left Server",
			color = wasBan and Webhook.COLORS.RED or Webhook.COLORS.AMBER,
			description = wasBan
				and "Banned after repeated scan timeouts and confirmed disconnected."
				or "Kicked for scan timeout and confirmed disconnected.",
			fields = U.arr({
				{
					name = "Action",
					value = wasBan and "`/ban`" or "`/kick`",
					inline = true,
				},
				{
					name = "Reason",
					value = "`No hive data detected`",
					inline = true,
				},
				{
					name = "Missing For",
					value = elapsedSeconds and string.format("`%ds`", elapsedSeconds) or "`unknown`",
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendBanFailedNotification(playerName, reason, attempts)
		local count = attempts or 1
		local embed = {
			author = makeAuthor("REMOVAL FAILED", "mon-alert"),
			title = tostring(playerName) .. " — Still In Server",
			color = Webhook.COLORS.AMBER,
			description = string.format(
				"Could not remove player after **%d** attempt%s. Manual check recommended.",
				count,
				count > 1 and "s" or ""
			),
			fields = U.arr({
				{
					name = "Reason",
					value = "`" .. tostring(reason or "Unknown") .. "`",
					inline = true,
				},
				{
					name = "Attempts",
					value = "`" .. tostring(count) .. "`",
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendBanVerifiedNotification(playerName, reason, attempts)
		local embed = {
			author = makeAuthor("REMOVAL CONFIRMED", "mon-pass"),
			title = tostring(playerName) .. " — Left Server",
			color = Webhook.COLORS.GREEN,
			description = emoji("check") .. "Confirmed that the player is no longer in the server.",
			fields = U.arr({
				{
					name = "Reason",
					value = "`" .. tostring(reason or "Unknown") .. "`",
					inline = true,
				},
				{
					name = "Attempts",
					value = "`" .. tostring(attempts or 1) .. "`",
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendTestNotification()
		local embed = {
			author = makeAuthor("WEBHOOK TEST", "mon-test"),
			title = "Connection Verified",
			color = Webhook.COLORS.GREEN,
			description = emoji("check") .. "HiveMind VIP Server Monitor webhook delivery and custom icon rendering are active.",
		}
		local linkField = configureLinkField()
		if linkField then
			embed.fields = U.arr({ linkField })
		end
		return Webhook.Send(embed)
	end

	function Webhook.SendLagAlertBurst(pingMs, physFps, uptimeStr, sustainedSec, playerCount, maxPlayers, isTest)
		if not G.IsMonitorWebhookConfigured() then
			return false, "Monitor webhook not configured"
		end

		local uid = U.trim(G.Config.monitor.discordUserId)
		local mention = (uid ~= "") and ("<@" .. uid .. "> ") or ""
		local tag = isTest and "TEST · LAG ALERT" or "LAG ALERT"
		local autoOn = (G.Config.monitor.autoResetOnLag == true)

		local desc = "Sustained server lag detected. Open **HiveMind > Monitor > Server Health & Reset** to kick everyone and refresh the VIP server."
		if isTest then
			desc = "Manual test of the 3-ping server lag alert burst. No players were kicked."
		elseif autoOn then
			desc = "Sustained server lag detected — **Auto-Reset is ON** and will kick everyone to refresh the VIP server."
		end

		local fields = {
			{ name = fieldTitle("Ping", "ping"), value = string.format("`%d ms`", pingMs or 0), inline = true },
			{ name = fieldTitle("Physics FPS", "fps"), value = string.format("`%d`", physFps or 0), inline = true },
			{ name = fieldTitle("Server Uptime", "uptime"), value = "`" .. tostring(uptimeStr or "--") .. "`", inline = true },
			{ name = fieldTitle("Players", "players"), value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6), inline = true },
			{ name = "Sustained", value = isTest and "`Manual test`" or string.format("`%ds`", sustainedSec or 0), inline = true },
			{ name = "Auto-Reset", value = autoOn and "`Enabled`" or "`Off`", inline = true },
		}
		local linkField = configureLinkField()
		if linkField then
			fields[#fields + 1] = linkField
		end

		local embed = {
			author = makeAuthor(isTest and "TEST · SERVER LAG ALERT" or "SERVER LAG DETECTED", "mon-lag"),
			title = isTest
				and "Lag Alert Burst Preview"
				or (autoOn and "Auto-Reset Triggering" or "VIP Server Reset Recommended"),
			color = isTest and Webhook.COLORS.AMBER or Webhook.COLORS.RED,
			description = desc,
			fields = U.arr(fields),
		}

		local ok1, msg1 = Webhook.Send(
			embed,
			mention .. string.format("[%s 1/3] Sustained server lag — Ping: %dms (PhysFPS: %d)", tag, pingMs or 0, physFps or 0)
		)
		Env.tWait(1.5)
		Webhook.Send(
			nil,
			mention .. string.format("[%s 2/3] Server still lagging — Ping: %dms · Uptime: %s", tag, pingMs or 0, tostring(uptimeStr or "--"))
		)
		Env.tWait(1.5)
		Webhook.Send(
			nil,
			mention .. string.format("[%s 3/3] Open HiveMind > Monitor to Kick All & Reset VIP server.", tag)
		)
		return ok1, msg1
	end

	function Webhook.SendServerResetNotification(targetCount, autoLeave, reasonText)
		local fields = {
			{
				name = fieldTitle("Targets", "players"),
				value = string.format("`%d player(s)`", targetCount or 0),
				inline = true,
			},
			{
				name = "Host Action",
				value = autoLeave and "`Leave after sweep`" or "`Stay in server`",
				inline = true,
			},
		}
		if type(reasonText) == "string" and reasonText ~= "" then
			fields[#fields + 1] = {
				name = "Reason",
				value = "`" .. reasonText .. "`",
				inline = true,
			}
		end
		local linkField = configureLinkField()
		if linkField then
			fields[#fields + 1] = linkField
		end

		local embed = {
			author = makeAuthor("VIP SERVER RESET", "mon-reset"),
			title = "Kick Sweep Started",
			color = Webhook.COLORS.AMBER,
			description = "Temporarily removing non-host players to refresh the VIP server instance.",
			fields = U.arr(fields),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendServerResetCompleteNotification(remainingCount, autoLeave)
		local rem = remainingCount or 0
		local clean = (rem == 0)
		local embed = {
			author = makeAuthor("VIP SERVER RESET", clean and "mon-pass" or "mon-reset"),
			title = autoLeave and "Sweep Complete — Leaving" or "Sweep Complete",
			color = clean and Webhook.COLORS.GREEN or Webhook.COLORS.AMBER,
			description = autoLeave
				and "Kick sweep finished. Host is disconnecting now to complete the VIP server reset."
				or "Kick sweep finished. Host remains in the server.",
			fields = U.arr({
				{
					name = "Remaining",
					value = string.format("`%d other player(s)`", rem),
					inline = true,
				},
				{
					name = "Host Action",
					value = autoLeave and "`Disconnecting`" or "`Staying`",
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	function Webhook.SendDisconnectNotification(errText, errCode, willRejoin, fieldName, blessing)
		local codeNum = tonumber(errCode) or 0
		local isRejoin = (willRejoin == true)
		local authorLabel = isRejoin and "DISCONNECTED · REJOINING" or "DISCONNECTED"
		local authorIcon = isRejoin and "mon-reset" or "mon-alert"
		local color = isRejoin and Webhook.COLORS.AMBER or Webhook.COLORS.RED
		local uid = U.trim(G.Config.monitor.discordUserId)
		local mention = (not isRejoin and uid ~= "") and ("<@" .. uid .. "> ") or nil

		local fields = {
			{
				name = "Error",
				value = "`" .. tostring(errText or "Disconnected"):sub(1, 180) .. "`",
				inline = false,
			},
			{
				name = "Code",
				value = codeNum > 0 and string.format("`%d`", codeNum) or "`—`",
				inline = true,
			},
			{
				name = "Field",
				value = "`" .. tostring(fieldName or "Unknown") .. "`",
				inline = true,
			},
			{
				name = "Blessing",
				value = string.format("`x%d`", tonumber(blessing) or 0),
				inline = true,
			},
		}

		local embed = {
			author = makeAuthor(authorLabel, authorIcon),
			title = (LP and LP.Name) or "Host",
			color = color,
			description = isRejoin
				and "Connection lost. HiveMind is attempting to rejoin automatically."
				or "Connection lost. Auto-rejoin is paused or disabled.",
			fields = U.arr(fields),
		}
		return Webhook.Send(embed, mention)
	end

	function Webhook.SendRejoinSuccessNotification(downtimeSec, isPrivate, playerCount, maxPlayers)
		local targetLbl = isPrivate and "Private (VIP)" or "Public / Same"
		local embed = {
			author = makeAuthor("REJOIN COMPLETE", "mon-pass"),
			title = (LP and LP.Name) or "Host",
			color = Webhook.COLORS.GREEN,
			description = emoji("check") .. "Back in Bee Swarm Simulator with HiveMind active.",
			fields = U.arr({
				{
					name = "Server Type",
					value = "`" .. targetLbl .. "`",
					inline = true,
				},
				{
					name = fieldTitle("Downtime", "uptime"),
					value = "`" .. formatPlaytime(tonumber(downtimeSec) or 0) .. "`",
					inline = true,
				},
				{
					name = fieldTitle("Players", "players"),
					value = string.format("`%d / %d`", playerCount or 0, maxPlayers or 6),
					inline = true,
				},
			}),
		}
		return Webhook.Send(embed)
	end

	G.Monitor.Webhook = Webhook
	return Webhook
end

-- >>> module: monitor/engine.lua
_G.BlueHiveSync._mods["monitor/engine"] = function()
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
end

-- >>> module: monitor/lag.lua
_G.BlueHiveSync._mods["monitor/lag"] = function()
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
end

-- >>> module: monitor/antilag.lua
_G.BlueHiveSync._mods["monitor/antilag"] = function()
	-- monitor/antilag.lua — Safe, reversible mobile anti-lag preset (zero hooks, zero instance destruction).
	local G = _G.BlueHiveSync
	local Lighting = G.Services.Lighting

	local AntiLag = {
		Enabled = false,
	}

	local function captureBaseline()
		if type(G._antiLagSnapshot) == "table" then
			return G._antiLagSnapshot
		end
		local snap = {}
		pcall(function()
			local r = settings().Rendering
			snap.qualityLevel = r.QualityLevel
		end)
		pcall(function()
			if Lighting then
				snap.globalShadows = Lighting.GlobalShadows
				snap.fogEnd = Lighting.FogEnd
			end
		end)
		pcall(function()
			local tr = workspace and workspace.Terrain
			if tr then
				snap.waterWaveSize = tr.WaterWaveSize
				snap.waterWaveSpeed = tr.WaterWaveSpeed
				snap.waterReflectance = tr.WaterReflectance
				snap.waterTransparency = tr.WaterTransparency
			end
		end)
		G._antiLagSnapshot = snap
		return snap
	end

	function AntiLag.Apply(enabled)
		local on = (enabled == true)
		if on then
			captureBaseline()
			pcall(function()
				settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
			end)
			pcall(function()
				if Lighting then
					Lighting.GlobalShadows = false
					Lighting.FogEnd = 1000000000
				end
			end)
			pcall(function()
				local tr = workspace and workspace.Terrain
				if tr then
					tr.WaterWaveSize = 0
					tr.WaterWaveSpeed = 0
					tr.WaterReflectance = 0
					tr.WaterTransparency = 0
				end
			end)
			AntiLag.Enabled = true
			return true
		end
		return AntiLag.Restore()
	end

	function AntiLag.Restore()
		local snap = G._antiLagSnapshot
		if type(snap) == "table" then
			pcall(function()
				if snap.qualityLevel ~= nil then
					settings().Rendering.QualityLevel = snap.qualityLevel
				end
			end)
			pcall(function()
				if Lighting then
					if snap.globalShadows ~= nil then
						Lighting.GlobalShadows = snap.globalShadows
					end
					if snap.fogEnd ~= nil then
						Lighting.FogEnd = snap.fogEnd
					end
				end
			end)
			pcall(function()
				local tr = workspace and workspace.Terrain
				if tr then
					if snap.waterWaveSize ~= nil then
						tr.WaterWaveSize = snap.waterWaveSize
					end
					if snap.waterWaveSpeed ~= nil then
						tr.WaterWaveSpeed = snap.waterWaveSpeed
					end
					if snap.waterReflectance ~= nil then
						tr.WaterReflectance = snap.waterReflectance
					end
					if snap.waterTransparency ~= nil then
						tr.WaterTransparency = snap.waterTransparency
					end
				end
			end)
		end
		AntiLag.Enabled = false
		return true
	end

	G.Monitor.AntiLag = AntiLag
	return AntiLag
end

-- >>> module: monitor/rejoin.lua
_G.BlueHiveSync._mods["monitor/rejoin"] = function()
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

	local WATCHER_SRC = "-- Post-teleport recovery watcher for HiveMind Auto-Rejoin (embedded by scripts/build.mjs).\n-- Pure Lua 5.1; runs while the destination server is still loading.\nlocal source, loader, hivemindLoader, retries, placeId, linkCode, publicFallback = ...\n\nlocal okExp, ExperienceService = pcall(function()\n	return game:GetService(\"ExperienceService\")\nend)\nlocal okGui, GuiService = pcall(function()\n	return game:GetService(\"GuiService\")\nend)\nif not okExp or not ExperienceService or not okGui or not GuiService then\n	return\nend\n\nlocal function waitSec(sec)\n	if task and type(task.wait) == \"function\" then\n		task.wait(sec)\n	else\n		wait(sec)\n	end\nend\n\nlocal function findQueueFn()\n	local env = (type(getgenv) == \"function\" and getgenv()) or nil\n	local names = { \"queue_on_teleport\", \"queueonteleport\", \"queueteleport\" }\n	for i = 1, #names do\n		local n = names[i]\n		if env and type(env[n]) == \"function\" then\n			return env[n]\n		end\n		if type(_G[n]) == \"function\" then\n			return _G[n]\n		end\n	end\n	return nil\nend\n\nlocal queueFn = findQueueFn()\nlocal attemptsLeft = tonumber(retries) or 0\nlocal useFallback = (publicFallback == true)\n\nwhile not game:IsLoaded() do\n	waitSec(1)\n	local okCode, codeVal = pcall(function()\n		return GuiService:GetErrorCode().Value\n	end)\n	local code = (okCode and tonumber(codeVal)) or 0\n	if code >= 512 and code < 768 then\n		waitSec(5)\n		if queueFn and type(hivemindLoader) == \"string\" and hivemindLoader ~= \"\" then\n			pcall(queueFn, hivemindLoader)\n		end\n\n		local params = {\n			placeId = placeId,\n		}\n\n		-- 524 = PlaceLaunchUnauthorized (expired/unauthorized VIP link)\n		if attemptsLeft > 1 and code ~= 524 and type(linkCode) == \"string\" and linkCode ~= \"\" then\n			params.linkCode = linkCode\n			if queueFn and type(loader) == \"string\" and type(source) == \"string\" then\n				local fbStr = useFallback and \"true\" or \"false\"\n				local nextCmd = string.format(loader, source, loader, hivemindLoader, attemptsLeft - 1, placeId, linkCode, fbStr)\n				pcall(queueFn, nextCmd)\n			end\n			pcall(function()\n				ExperienceService:LaunchExperience(params)\n			end)\n			return\n		end\n\n		if useFallback then\n			pcall(function()\n				ExperienceService:LaunchExperience(params)\n			end)\n		end\n		return\n	end\nend"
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
end

-- >>> module: ui/theme.lua
_G.BlueHiveSync._mods["ui/theme"] = function()
	-- ui/theme.lua — Elerium palette, verified Lucide icons, and safe Mouse+Touch UI helpers.
	local G = _G.BlueHiveSync
	local UIS = G.Services.UIS
	local ST = G.State

	local Theme = {
		C = {
			Acc = Color3.fromRGB(41, 74, 122),
			Bg = Color3.fromRGB(21, 22, 23),
			Tab = Color3.fromRGB(30, 30, 30),
			Fld = Color3.fromRGB(42, 42, 42),
			Obj = Color3.fromRGB(52, 53, 56),
			ObjL = Color3.fromRGB(65, 67, 71),
			Txt = Color3.fromRGB(237, 237, 237),
			Mut = Color3.fromRGB(185, 190, 198),
			Gold = Color3.fromRGB(245, 185, 66),
			Grn = Color3.fromRGB(62, 201, 143),
			Red = Color3.fromRGB(240, 104, 112),
			Sky = Color3.fromRGB(86, 178, 255),
			GrnBg = Color3.fromRGB(28, 46, 38),
			RedBg = Color3.fromRGB(52, 30, 34),
			GoldBg = Color3.fromRGB(50, 42, 26),
			SkyBg = Color3.fromRGB(28, 38, 52),
		},
		ICO = {
			Ind = "https://www.roblox.com/Thumbs/Asset.ashx?width=420&height=420&assetId=4731371541",
			Sync = "rbxassetid://10723415903",
			Hook = "rbxassetid://10723426722",
			Mon = "rbxassetid://10734951847",
			Set = "rbxassetid://10734950309",
			Log = "rbxassetid://10734982144",
			Rip = "rbxassetid://266543268",
			MBase = "rbxasset://textures/ui/TopBar/iconBase.png",
		},
		TW = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	}

	function Theme.mk(cls, props, parent)
		local o = Instance.new(cls)
		if props then
			for k, v in pairs(props) do
				o[k] = v
			end
		end
		if parent then
			o.Parent = parent
		end
		return o
	end

	function Theme.cr(p, r)
		return Theme.mk("UICorner", { CornerRadius = UDim.new(0, r) }, p)
	end

	function Theme.pd(p, t, b, l, r)
		return Theme.mk("UIPadding", {
			PaddingTop = UDim.new(0, t or 0),
			PaddingBottom = UDim.new(0, b or 0),
			PaddingLeft = UDim.new(0, l or 0),
			PaddingRight = UDim.new(0, r or 0),
		}, p)
	end

	function Theme.ls(p, gap, dir)
		return Theme.mk("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, gap or 4),
			FillDirection = dir or Enum.FillDirection.Vertical,
		}, p)
	end

	function Theme.txt(par, t, sz, col, font, props)
		local p = {
			BackgroundTransparency = 1,
			Font = font or Enum.Font.GothamMedium,
			Text = t,
			TextColor3 = col or Theme.C.Txt,
			TextSize = sz or 12,
			TextXAlignment = Enum.TextXAlignment.Left,
		}
		if props then
			for k, v in pairs(props) do
				p[k] = v
			end
		end
		return Theme.mk("TextLabel", p, par)
	end

	function Theme.drag(handle, target, onTap)
		local on = false
		local dIn = nil
		local sPos = nil
		local fPos = nil
		local moved = false

		handle.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
				on = true
				moved = false
				dIn = i
				sPos = i.Position
				fPos = target.Position
				i.Changed:Connect(function()
					if i.UserInputState == Enum.UserInputState.End then
						if on and not moved and onTap then
							onTap()
						end
						on = false
					end
				end)
			end
		end)

		local conn = UIS.InputChanged:Connect(function(i)
			if on and (i.UserInputType == Enum.UserInputType.MouseMovement or i == dIn) then
				local d = i.Position - sPos
				if d.Magnitude > 5 then
					moved = true
				end
				if moved then
					target.Position = UDim2.new(
						fPos.X.Scale,
						fPos.X.Offset + d.X,
						fPos.Y.Scale,
						fPos.Y.Offset + d.Y
					)
				end
			end
		end)
		ST.conns[#ST.conns + 1] = conn
	end

	G.Theme = Theme
	return Theme
end

-- >>> module: ui/notify.lua
_G.BlueHiveSync._mods["ui/notify"] = function()
	-- ui/notify.lua — Bottom-right Elerium toast notification stack with countdown bar.
	local G = _G.BlueHiveSync
	local TS = G.Services.TS
	local Env = G.Env
	local ST = G.State
	local Th = G.Theme
	local C = Th.C

	local N = {}

	function N.attach(screen)
		local box = Th.mk("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			BackgroundTransparency = 1,
			Position = UDim2.new(1, -12, 1, -12),
			Size = UDim2.fromOffset(265, 220),
		}, screen)
		local lay = Th.ls(box, 6)
		lay.VerticalAlignment = Enum.VerticalAlignment.Bottom

		local function notify(title, desc, kind)
			if not ST.alive then
				return
			end
			local palette = { ok = C.Grn, warn = C.Gold, err = C.Red, info = C.Sky }
			local ac = palette[kind] or C.Acc

			local card = Th.mk("Frame", {
				Active = true,
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = C.Bg,
				BackgroundTransparency = 0.04,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 0),
			}, box)
			Th.cr(card, 8)
			Th.pd(card, 10, 10, 12, 12)
			Th.ls(card, 4)
			Th.mk("UIStroke", { Color = ac, Thickness = 1, Transparency = 0.45 }, card)

			local hdr = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16) }, card)
			Th.txt(hdr, tostring(title or "Blue Hive Sync"), 12, Color3.new(1, 1, 1), Enum.Font.GothamBold, {
				Size = UDim2.new(1, -20, 1, 0),
			})
			local cls = Th.mk("TextButton", {
				BackgroundTransparency = 1,
				Font = Enum.Font.GothamBold,
				Text = "x",
				TextColor3 = C.Mut,
				TextSize = 13,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(16, 16),
			}, hdr)

			Th.txt(card, tostring(desc or ""), 11, C.Mut, Enum.Font.Gotham, {
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				Size = UDim2.new(1, 0, 0, 0),
			})

			local bg = Th.mk("Frame", { BackgroundColor3 = C.Obj, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3) }, card)
			Th.cr(bg, 2)
			local fl = Th.mk("Frame", { BackgroundColor3 = ac, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, bg)
			Th.cr(fl, 2)

			local gone = false
			local function bye()
				if gone then
					return
				end
				gone = true
				pcall(function()
					card:Destroy()
				end)
			end
			cls.Activated:Connect(bye)
			TS:Create(fl, TweenInfo.new(3.8, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
			Env.tDelay(3.9, bye)
		end

		G.Notify = notify
		return notify
	end

	return N
end

-- >>> module: ui/window.lua
_G.BlueHiveSync._mods["ui/window"] = function()
	-- ui/window.lua — Elerium window frame, Lucide rail, mobile toggle, folders & controls.
	local G = _G.BlueHiveSync
	local TS = G.Services.TS
	local UIS = G.Services.UIS
	local TextService = G.Services.TextService
	local LP = G.Account.LP
	local BADGE = G.Account.BADGE
	local U = G.Util
	local Env = G.Env
	local ST = G.State
	local Th = G.Theme
	local C = Th.C
	local ICO = Th.ICO
	local NotifyMod = G.Require("ui/notify")

	local Win = {}

	local function resolveGuiParent()
		if type(gethui) == "function" then
			local ok, h = pcall(gethui)
			if ok and h then
				return h
			end
		end
		local okCore, core = pcall(function()
			return G.Services.CoreGui
		end)
		if okCore and core then
			return core
		end
		return LP:WaitForChild("PlayerGui")
	end

	function Win.create()
		local gPar = resolveGuiParent()
		local scr = Th.mk("ScreenGui", {
			Name = "BlueHiveSyncElerium",
			DisplayOrder = 10,
			ResetOnSpawn = false,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		}, gPar)
		pcall(function()
			scr.ScreenInsets = Enum.ScreenInsets.None
		end)

		local vp = scr.AbsoluteSize
		if vp.X < 100 then
			vp = Vector2.new(1280, 720)
		end
		local isDesk = vp.X >= 800 and vp.Y >= 480 and not Env.isTouch
		local W = isDesk and 560 or math.min(430, math.max(320, vp.X - 24))
		local H = isDesk and 330 or math.min(285, math.max(240, vp.Y - 60))

		local main = Th.mk("Frame", {
			Active = true,
			BackgroundColor3 = C.Bg,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Size = UDim2.fromOffset(W, H),
			Position = UDim2.fromOffset(math.max(8, (vp.X - W) / 2), math.max(12, (vp.Y - H) / 2)),
		}, scr)
		Th.cr(main, 6)
		Th.mk("UIStroke", { Color = Color3.fromRGB(58, 62, 70), Thickness = 1, Transparency = 0.25 }, main)

		-- Title bar
		local tBar = Th.mk("Frame", { Active = true, BackgroundColor3 = C.Acc, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 26) }, main)
		Th.cr(tBar, 6)
		local tFix = Th.mk("Frame", { BackgroundColor3 = C.Acc, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -6), Size = UDim2.new(1, 0, 0, 6) }, tBar)
		Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Hook, ImageColor3 = C.Gold, Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(16, 16) }, tBar)
		Th.txt(tBar, "HiveMind  ·  " .. LP.Name, 13, Color3.new(1, 1, 1), Enum.Font.GothamBold, {
			Position = UDim2.fromOffset(29, 0),
			Size = UDim2.new(1, -92, 1, 0),
		})

		local pillText = "BSS Sync"
		local pw = Env.clamp(TextService:GetTextSize(pillText, 10, Enum.Font.GothamBold, Vector2.new(140, 20)).X + 12, 48, 140)
		local pillLbl = Th.txt(tBar, pillText, 10, Color3.fromRGB(16, 20, 28), Enum.Font.GothamBold, {
			BackgroundTransparency = 0.2,
			BackgroundColor3 = C.Sky,
			BorderSizePixel = 0,
			TextXAlignment = Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -30, 0.5, 0),
			Size = UDim2.fromOffset(pw, 16),
		})
		Th.cr(pillLbl, 4)

		local function setPill(txt, bgCol)
			pcall(function()
				local s = tostring(txt or "")
				pillLbl.Text = s
				local nw = Env.clamp(TextService:GetTextSize(s, 10, Enum.Font.GothamBold, Vector2.new(160, 20)).X + 12, 48, 140)
				pillLbl.Size = UDim2.fromOffset(nw, 16)
				if bgCol then
					pillLbl.BackgroundColor3 = bgCol
				end
			end)
		end

		local colBtn = Th.mk("ImageButton", {
			BackgroundTransparency = 1,
			Image = ICO.Ind,
			Rotation = 90,
			Position = UDim2.new(1, -24, 0, 3),
			Size = UDim2.fromOffset(20, 20),
		}, tBar)
		Th.drag(tBar, main)

		local collapsed = false
		colBtn.Activated:Connect(function()
			collapsed = not collapsed
			local rot = 90
			local targetH = H
			if collapsed then
				rot = 180
				targetH = 26
			end
			TS:Create(colBtn, Th.TW, { Rotation = rot }):Play()
			TS:Create(main, Th.TW, { Size = UDim2.fromOffset(W, targetH) }):Play()
			tFix.Visible = not collapsed
		end)

		-- Tab rail
		local rail = Th.mk("Frame", { BackgroundColor3 = C.Tab, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 26), Size = UDim2.new(0, 90, 1, -26) }, main)
		local tabList = Th.mk("ScrollingFrame", {
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			ScrollBarThickness = 0,
			Position = UDim2.fromOffset(5, 6),
			Size = UDim2.new(1, -10, 1, -12),
		}, rail)
		Th.ls(tabList, 4)

		-- Draggable floating mobile toggle
		local mBtn = Th.mk("ImageButton", {
			BackgroundTransparency = 1,
			Image = ICO.MBase,
			Position = UDim2.new(0.5, -22, 0, 14),
			Size = UDim2.fromOffset(44, 44),
			Visible = G.Config.showMobileToggle == true,
		}, scr)
		Th.cr(mBtn, 8)
		Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Hook, ImageColor3 = C.Sky, Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(26, 26) }, mBtn)
		Th.drag(mBtn, mBtn, function()
			main.Visible = not main.Visible
		end)

		NotifyMod.attach(scr)

		-- PC hotkey: `;` (Semicolon)
		ST.conns[#ST.conns + 1] = UIS.InputBegan:Connect(function(i)
			if ST.alive and i.KeyCode == Enum.KeyCode.Semicolon and not UIS:GetFocusedTextBox() then
				main.Visible = not main.Visible
			end
		end)

		local tabRecords = {}
		local function selTab(rec)
			for idx = 1, #tabRecords do
				local x = tabRecords[idx]
				local on = (x == rec)
				x.p.Visible = on
				if on then
					x.b.BackgroundTransparency = 0.08
					x.b.BackgroundColor3 = C.Acc
				else
					x.b.BackgroundTransparency = 0.94
					x.b.BackgroundColor3 = Color3.new(1, 1, 1)
				end
			end
		end

		local function mkTab(nm, ico)
			local b = Th.mk("TextButton", {
				AutoButtonColor = false,
				BackgroundColor3 = Color3.new(1, 1, 1),
				BackgroundTransparency = 0.94,
				BorderSizePixel = 0,
				Text = "",
				Size = UDim2.new(1, 0, 0, 26),
			}, tabList)
			Th.cr(b, 4)
			Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ico, ImageColor3 = C.Txt, Position = UDim2.fromOffset(7, 6), Size = UDim2.fromOffset(14, 14) }, b)
			Th.txt(b, nm, 11.5, C.Txt, Enum.Font.GothamBold, { Position = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -28, 1, 0) })

			local pg = Th.mk("ScrollingFrame", {
				AutomaticCanvasSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				CanvasSize = UDim2.new(),
				ScrollBarThickness = 4,
				ScrollBarImageColor3 = C.ObjL,
				Position = UDim2.fromOffset(96, 32),
				Size = UDim2.new(1, -102, 1, -38),
				Visible = false,
			}, main)
			Th.pd(pg, 0, 8, 0, 4)

			local rc = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0) }, pg)
			local lc = rc
			local rCol = rc
			if isDesk then
				Th.ls(rc, 6, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Top
				lc = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(0.5, -3, 0, 0) }, rc)
				Th.ls(lc, 6)
				rCol = Th.mk("Frame", { AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Size = UDim2.new(0.5, -3, 0, 0) }, rc)
				Th.ls(rCol, 6)
			else
				Th.ls(rc, 6)
			end

			local rec = { b = b, p = pg }
			tabRecords[#tabRecords + 1] = rec
			b.Activated:Connect(function()
				selTab(rec)
			end)
			if #tabRecords == 1 then
				selTab(rec)
			end

			return {
				Select = function()
					selTab(rec)
				end,
				Folder = function(ft, right, defaultOpen)
					local par = (right and isDesk) and rCol or lc
					local open = (defaultOpen ~= false)
					local fl = Th.mk("Frame", {
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundColor3 = C.Tab,
						BorderSizePixel = 0,
						ClipsDescendants = true,
						Size = UDim2.new(1, 0, 0, 24),
					}, par)
					Th.cr(fl, 5)
					local hd = Th.mk("TextButton", {
						AutoButtonColor = false,
						BackgroundColor3 = C.Fld,
						BorderSizePixel = 0,
						Text = "",
						Size = UDim2.new(1, 0, 0, 24),
					}, fl)
					Th.cr(hd, 5)
					local titleLbl = Th.txt(hd, ft, 12, C.Txt, Enum.Font.GothamBold, { Position = UDim2.fromOffset(9, 0), Size = UDim2.new(1, -30, 1, 0) })
					local ind = Th.mk("ImageLabel", { BackgroundTransparency = 1, Image = ICO.Ind, Rotation = open and 90 or 180, Position = UDim2.new(1, -22, 0, 3), Size = UDim2.fromOffset(18, 18) }, hd)
					local bx = Th.mk("Frame", {
						AutomaticSize = Enum.AutomaticSize.Y,
						BackgroundTransparency = 1,
						Position = UDim2.fromOffset(0, 24),
						Size = UDim2.new(1, 0, 0, 0),
						Visible = open,
					}, fl)
					Th.pd(bx, 8, 8, 9, 9)
					Th.ls(bx, 6)

					hd.Activated:Connect(function()
						open = not open
						bx.Visible = open
						local rot = 180
						if open then
							rot = 90
						end
						TS:Create(ind, Th.TW, { Rotation = rot }):Play()
					end)

					local api = {}

					function api:SetTitle(nt)
						pcall(function()
							titleLbl.Text = tostring(nt or "")
						end)
					end

					function api:Container()
						local c = Th.mk("Frame", {
							AutomaticSize = Enum.AutomaticSize.Y,
							BackgroundTransparency = 1,
							Size = UDim2.new(1, 0, 0, 0),
						}, bx)
						Th.ls(c, 4)
						return c
					end

					function api:Label(t, col)
						local l = Th.txt(bx, tostring(t or ""), 11.5, col or C.Mut, Enum.Font.GothamMedium, {
							AutomaticSize = Enum.AutomaticSize.Y,
							TextWrapped = true,
							Size = UDim2.new(1, 0, 0, 0),
						})
						return {
							Set = function(nt, nc)
								pcall(function()
									l.Text = tostring(nt or "")
									if nc then
										l.TextColor3 = nc
									end
								end)
							end,
						}
					end

					function api:Button(lb, cb, col)
						local bg = col or C.Acc
						local fg = Color3.new(1, 1, 1)
						if col == C.Gold then
							fg = Color3.fromRGB(16, 20, 28)
						end
						local bt = Th.mk("TextButton", {
							AutoButtonColor = false,
							BackgroundColor3 = bg,
							BorderSizePixel = 0,
							ClipsDescendants = true,
							Font = Enum.Font.GothamBold,
							Text = lb,
							TextColor3 = fg,
							TextSize = 12,
							Size = UDim2.new(1, 0, 0, 24),
						}, bx)
						Th.cr(bt, 4)
						bt.Activated:Connect(function()
							local rp = Th.mk("ImageLabel", {
								BackgroundTransparency = 1,
								ImageTransparency = 0.55,
								Image = ICO.Rip,
								AnchorPoint = Vector2.new(0.5, 0.5),
								Position = UDim2.fromScale(0.5, 0.5),
								Size = UDim2.fromOffset(10, 10),
							}, bt)
							local sz = math.max(bt.AbsoluteSize.X, 80) * 1.4
							local tw = TS:Create(rp, TweenInfo.new(0.16), { Size = UDim2.fromOffset(sz, sz), ImageTransparency = 1 })
							tw.Completed:Once(function()
								rp:Destroy()
							end)
							tw:Play()
							if cb then
								Env.tSpawn(cb)
							end
						end)
						return {
							SetText = function(nt)
								pcall(function()
									bt.Text = nt
								end)
							end,
							SetColor = function(nbg, nfg)
								pcall(function()
									if nbg then
										bt.BackgroundColor3 = nbg
									end
									if nfg then
										bt.TextColor3 = nfg
									end
								end)
							end,
						}
					end

					function api:Switch(lb, val, chg, tip)
						local s = (val == true)
						local rw = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20) }, bx)
						local ck = Th.mk("TextButton", {
							AutoButtonColor = false,
							BackgroundColor3 = s and C.Acc or C.Obj,
							BorderSizePixel = 0,
							Font = Enum.Font.GothamBold,
							Text = s and "✓" or "",
							TextColor3 = Color3.new(1, 1, 1),
							TextSize = 12,
							Size = UDim2.fromOffset(18, 18),
							Position = UDim2.fromOffset(0, 1),
						}, rw)
						Th.cr(ck, 4)
						local rPad = tip and -45 or -25
						local tx = Th.mk("TextButton", {
							AutoButtonColor = false,
							BackgroundTransparency = 1,
							Font = Enum.Font.GothamMedium,
							Text = lb,
							TextColor3 = C.Txt,
							TextSize = 12,
							TextXAlignment = Enum.TextXAlignment.Left,
							Position = UDim2.fromOffset(25, 0),
							Size = UDim2.new(1, rPad, 1, 0),
						}, rw)
						if tip then
							local ib = Th.mk("ImageButton", {
								BackgroundTransparency = 1,
								Image = ICO.Sync,
								ImageTransparency = 0.4,
								Position = UDim2.new(1, -16, 0, 2),
								Size = UDim2.fromOffset(15, 15),
							}, rw)
							ib.Activated:Connect(function()
								if G.Notify then
									G.Notify(lb, tip, "info")
								end
							end)
						end
						local function tg()
							s = not s
							if s then
								ck.Text = "✓"
								TS:Create(ck, Th.TW, { BackgroundColor3 = C.Acc }):Play()
							else
								ck.Text = ""
								TS:Create(ck, Th.TW, { BackgroundColor3 = C.Obj }):Play()
							end
							if chg then
								chg(s)
							end
						end
						ck.Activated:Connect(tg)
						tx.Activated:Connect(tg)
					end

					function api:TextBox(ph, val, onSet, sec)
						local fr = Th.mk("Frame", { BackgroundColor3 = C.Obj, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 24) }, bx)
						Th.cr(fr, 4)
						local tb = Th.mk("TextBox", {
							BackgroundTransparency = 1,
							ClearTextOnFocus = false,
							Font = Enum.Font.GothamMedium,
							MultiLine = false,
							PlaceholderColor3 = C.Mut,
							PlaceholderText = ph,
							TextColor3 = C.Txt,
							TextSize = 11.5,
							TextTruncate = Enum.TextTruncate.AtEnd,
							TextXAlignment = Enum.TextXAlignment.Left,
							Position = UDim2.fromOffset(8, 0),
							Size = UDim2.new(1, -16, 1, 0),
						}, fr)
						local sv = U.trim(val or "")
						local function rn(ed)
							if ed then
								tb.Text = sv
							elseif sv == "" then
								tb.Text = ""
							elseif sec then
								tb.Text = ph .. ": " .. U.mask(sv)
							else
								tb.Text = ph .. ": " .. sv
							end
						end
						rn(false)
						tb.Focused:Connect(function()
							rn(true)
						end)
						tb.FocusLost:Connect(function()
							sv = U.trim(tb.Text)
							rn(false)
							if onSet then
								onSet(sv)
							end
						end)
						return {
							Get = function()
								local focused = false
								pcall(function()
									focused = tb:IsFocused()
								end)
								if focused then
									sv = U.trim(tb.Text)
								end
								return sv
							end,
							Set = function(nv)
								sv = U.trim(nv or "")
								rn(false)
							end,
						}
					end

					function api:NumberInput(lb, val, minVal, maxVal, isFloat, onSet)
						local rw = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22) }, bx)
						Th.txt(rw, lb, 11, C.Mut, Enum.Font.GothamMedium, {
							Size = UDim2.new(0.62, -4, 1, 0),
							TextTruncate = Enum.TextTruncate.AtEnd,
						})
						local fr = Th.mk("Frame", {
							BackgroundColor3 = C.Obj,
							BorderSizePixel = 0,
							AnchorPoint = Vector2.new(1, 0.5),
							Position = UDim2.new(1, 0, 0.5, 0),
							Size = UDim2.new(0.36, 0, 0, 20),
						}, rw)
						Th.cr(fr, 4)

						local cur = tonumber(val) or minVal or 0
						local function fmt(n)
							if isFloat then
								return string.format("%.2f", n)
							end
							return tostring(math.floor(n + 0.5))
						end

						local tb = Th.mk("TextBox", {
							BackgroundTransparency = 1,
							ClearTextOnFocus = false,
							Font = Enum.Font.GothamBold,
							MultiLine = false,
							Text = fmt(cur),
							TextColor3 = C.Txt,
							TextSize = 11,
							TextXAlignment = Enum.TextXAlignment.Center,
							Size = UDim2.fromScale(1, 1),
						}, fr)

						tb.FocusLost:Connect(function()
							local n = tonumber(tb.Text)
							if not n or n ~= n then
								tb.Text = fmt(cur)
								return
							end
							if minVal ~= nil and n < minVal then
								n = minVal
							end
							if maxVal ~= nil and n > maxVal then
								n = maxVal
							end
							if not isFloat then
								n = math.floor(n + 0.5)
							end
							cur = n
							tb.Text = fmt(cur)
							if onSet then
								onSet(cur)
							end
						end)

						return {
							Get = function()
								return cur
							end,
							Set = function(nv)
								local n = tonumber(nv)
								if n and n == n then
									if minVal ~= nil and n < minVal then
										n = minVal
									end
									if maxVal ~= nil and n > maxVal then
										n = maxVal
									end
									if not isFloat then
										n = math.floor(n + 0.5)
									end
									cur = n
									pcall(function()
										tb.Text = fmt(cur)
									end)
								end
							end,
						}
					end

					function api:CycleButton(lb, options, currentVal, onChange)
						local rw = Th.mk("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22) }, bx)
						Th.txt(rw, lb, 11, C.Mut, Enum.Font.GothamMedium, {
							Size = UDim2.new(0.56, -4, 1, 0),
							TextTruncate = Enum.TextTruncate.AtEnd,
						})

						local idx = 1
						for i = 1, #options do
							if options[i].value == currentVal then
								idx = i
								break
							end
						end

						local bt = Th.mk("TextButton", {
							AutoButtonColor = false,
							BackgroundColor3 = C.ObjL,
							BorderSizePixel = 0,
							Font = Enum.Font.GothamBold,
							Text = tostring(options[idx].display),
							TextColor3 = C.Txt,
							TextSize = 10.5,
							AnchorPoint = Vector2.new(1, 0.5),
							Position = UDim2.new(1, 0, 0.5, 0),
							Size = UDim2.new(0.42, 0, 0, 20),
						}, rw)
						Th.cr(bt, 4)

						bt.Activated:Connect(function()
							idx = (idx % #options) + 1
							local opt = options[idx]
							bt.Text = tostring(opt.display)
							if onChange then
								onChange(opt.value)
							end
						end)

						return {
							Set = function(val)
								for i = 1, #options do
									if options[i].value == val then
										idx = i
										pcall(function()
											bt.Text = tostring(options[i].display)
										end)
										break
									end
								end
							end,
						}
					end

					return api
				end,
			}
		end

		G.UI.Screen = scr
		G.UI.Main = main
		G.UI.MobileBtn = mBtn
		return { Screen = scr, MobileBtn = mBtn, mkTab = mkTab, SetPill = setPill }
	end

	return Win
end

-- >>> module: ui/tabs.lua
_G.BlueHiveSync._mods["ui/tabs"] = function()
	-- ui/tabs.lua — Builds Sync tab (hive-only send + live telemetry) and orchestrates all 5 tabs.
	local G = _G.BlueHiveSync
	local U = G.Util
	local ST = G.State
	local cfg = G.Config
	local C = G.Theme.C
	local ICO = G.Theme.ICO
	local Net = G.Network

	local Tabs = {}

	function Tabs.build(win, buildMonitorTabFn, buildWebhooksTabFn, buildConfigTabFn, buildLogsTabFn)
		local UI = G.UI
		local needSet = (U.trim(cfg.url) == "" or G.GetKey() == "")

		-- ── Tab 1: Sync (Hive Snapshot + Live Telemetry) ─────────────────────
		UI.syncTab = win.mkTab("Sync", ICO.Sync)
		local fSt = UI.syncTab.Folder("Hive Sync", false)
		local initMsg = needSet and "Paste your API Key in Config" or "Ready to sync"
		local initCol = needSet and C.Gold or C.Grn
		UI.stat = fSt:Label(initMsg, initCol)
		UI.clk = fSt:Label("Last: " .. ST.lastSent .. "  ·  Next Graph: --:--:--", C.Mut)
		UI.gr = fSt:Label("Graph Buffer: 0m  ·  Waiting", C.Sky)
		UI.sendBtn = fSt:Button("Send Hive Snapshot", function()
			Net.doSync("manual")
		end, C.Gold)

		local fLv = UI.syncTab.Folder("Live Telemetry", true)
		UI.lF = fLv:Label("State: —", C.Txt)
		UI.lB = fLv:Label("Backpack: —", C.Txt)
		UI.lH = fLv:Label("Est. Honey/hr: —", C.Gold)
		UI.lBf = fLv:Label("Bless / Bloat / Tide: —", C.Sky)
		UI.lN = fLv:Label("Nectars: —", C.Mut)

		-- ── Tabs 2–5: Monitor · Webhooks · Config · Logs ─────────────────────
		if type(buildMonitorTabFn) == "function" then
			buildMonitorTabFn(win)
		end
		if type(buildWebhooksTabFn) == "function" then
			buildWebhooksTabFn(win)
		end
		if type(buildConfigTabFn) == "function" then
			buildConfigTabFn(win)
		end
		if type(buildLogsTabFn) == "function" then
			buildLogsTabFn(win)
		end

		if needSet then
			if UI.monTab and (G.IsMonitorWebhookConfigured() or (cfg.monitor and cfg.monitor.autoStart)) then
				UI.monTab.Select()
			elseif UI.cfgTab then
				UI.cfgTab.Select()
			end
		end

		UI.UpdateLabels = function()
			local nextStr = "Paused"
			if cfg.autoEnabled then
				nextStr = U.cd(ST.nextAt - os.time())
			end
			UI.clk.Set("Last: " .. ST.lastSent .. "  ·  Next Graph: " .. nextStr)

			local buf = G.Buffer
			local tm = 0
			if buf and buf.windowStart then
				tm = math.floor(math.max(0, os.time() - buf.windowStart) / 60)
			end
			local Lv = G.Live
			local stTxt = "Other"
			if Lv.state == 1 then
				stTxt = "Gather"
			elseif Lv.state == 2 then
				stTxt = "Convert"
			end

			UI.gr.Set(string.format("Graph Buffer: %dm  ·  %s  ·  %d%% bag", tm, tostring(Lv.field), Lv.bag))
			UI.lF.Set("State: " .. stTxt .. " (" .. tostring(Lv.field) .. ")")
			UI.lB.Set("Backpack: " .. tostring(Lv.bag) .. "%")
			local hphStr = "Collecting..."
			if Lv.estHph > 0 then
				hphStr = U.short(Lv.estHph)
			end
			UI.lH.Set("Est. Honey/hr: " .. hphStr)
			UI.lBf.Set(string.format("Bless x%d · Bloat x%.2f · Tide x%.2f", Lv.blessing, Lv.bloat, Lv.tide))
			UI.lN.Set(string.format("COM %d%% · MOT %d%% · SAT %d%% · REF %d%% · INV %d%%", Lv.n.com, Lv.n.mot, Lv.n.sat, Lv.n.ref, Lv.n.inv))

			if UI.UpdateDevInfo then
				pcall(UI.UpdateDevInfo)
			end
		end
	end

	return Tabs
end

-- >>> module: ui/monitor_tab.lua
_G.BlueHiveSync._mods["ui/monitor_tab"] = function()
	-- ui/monitor_tab.lua — Live VIP private-server moderation operations (Monitor tab).
	local G = _G.BlueHiveSync
	local Players = G.Services.Players
	local LP = G.Account.LP
	local Env = G.Env
	local Th = G.Theme
	local C = Th.C
	local ICO = Th.ICO

	local MonitorTab = {}

	local function clearContainer(box)
		if not box then
			return
		end
		local kids = box:GetChildren()
		for i = 1, #kids do
			local ch = kids[i]
			if ch:IsA("Frame") or ch:IsA("TextLabel") or ch:IsA("TextButton") then
				ch:Destroy()
			end
		end
	end

	local function makeRow(parent, bg, accent, height)
		local row = Th.mk("Frame", {
			BackgroundColor3 = bg,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Size = UDim2.new(1, 0, 0, height or 24),
		}, parent)
		Th.cr(row, 4)
		Th.mk("Frame", {
			BackgroundColor3 = accent,
			BorderSizePixel = 0,
			Size = UDim2.new(0, 3, 1, 0),
		}, row)
		return row
	end

	function MonitorTab.build(win)
		local UI = G.UI
		local mcfg = G.Config.monitor
		local Engine = G.Monitor.Engine
		local MonState = G.Monitor.State
		local Chat = G.Monitor.Chat
		local Lag = G.Monitor.Lag

		UI.monTab = win.mkTab("Monitor", ICO.Mon)

		-- ── Left Column: Live Players & Kicked/Banned ────────────────────────
		local fPlayers = UI.monTab.Folder("Live Players (0/" .. tostring(mcfg.maxPlayers or 6) .. ")", false, true)
		local statusLbl = fPlayers:Label("PAUSED · " .. (mcfg.useKick and "/kick" or "/ban"), C.Mut)
		local playerBox = fPlayers:Container()

		local fBanned = UI.monTab.Folder("Kicked / Banned", false, true)
		local bannedBox = fBanned:Container()

		-- ── Right Column: Live Controls & Server Health / Reset ──────────────
		local fCtrl = UI.monTab.Folder("Live Controls", true, true)
		local toggleBtn = fCtrl:Button("Start Monitor", function()
			Engine.Toggle()
		end, C.Grn)

		fCtrl:Button("Scan Now", function()
			if MonState.IsRunning then
				local res = Engine.RunCycle()
				if G.Notify then
					G.Notify("Monitor Scan", string.format("Checked %d (%d pass, %d fail).", res.checked, res.passed, res.failed), "info")
				end
			else
				Engine.ScanOnly()
				if G.Notify then
					G.Notify("Monitor Preview", "Updated live hive preview (paused).", "info")
				end
			end
		end, C.Acc)

		local manualIn = fCtrl:TextBox("Player to kick/ban", "", nil, false)
		local manualBtn = fCtrl:Button(mcfg.useKick and "Kick Player" or "Ban Player", function()
			local target = manualIn.Get()
			local ok, msg = Engine.ManualBan(target)
			if G.Notify then
				G.Notify("Manual Action", msg, ok and "warn" or "err")
			end
			if ok then
				manualIn.Set("")
			end
		end, C.Red)

		local lowestBtn
		local lowestArmed = false
		local lowestToken = 0
		local lowestTarget = nil
		lowestBtn = fCtrl:Button("Kick Lowest Stats", function()
			if not lowestArmed then
				local pick, _, skipped = Engine.GetLowestStatsPlayer(true)
				if not pick then
					if G.Notify then
						local msg = skipped > 0
							and string.format("No scanned non-whitelisted players (%d unscanned).", skipped)
							or "No eligible non-whitelisted players."
						G.Notify("Kick Lowest Stats", msg, "warn")
					end
					return
				end
				lowestArmed = true
				lowestTarget = pick.playerName
				lowestToken = lowestToken + 1
				local myToken = lowestToken
				lowestBtn.SetText(string.format("Confirm: %s (%.1f)", pick.playerName, pick.avgLevel))
				lowestBtn.SetColor(C.Gold, Color3.fromRGB(16, 20, 28))
				if G.Notify then
					G.Notify(
						"Confirm Lowest Stats Kick",
						string.format(
							"Tap again within 5s to /kick %s (Avg %.1f · %.0f%% · %d bees).",
							pick.playerName,
							pick.avgLevel,
							pick.percentAtLevel * 100,
							pick.totalBees
						),
						"warn"
					)
				end
				Env.tDelay(5, function()
					if lowestArmed and lowestToken == myToken then
						lowestArmed = false
						lowestTarget = nil
						lowestBtn.SetText("Kick Lowest Stats")
						lowestBtn.SetColor(C.ObjL, Color3.new(1, 1, 1))
					end
				end)
				return
			end

			local confirmed = lowestTarget
			lowestArmed = false
			lowestTarget = nil
			lowestToken = lowestToken + 1
			lowestBtn.SetText("Kick Lowest Stats")
			lowestBtn.SetColor(C.ObjL, Color3.new(1, 1, 1))
			local ok, msg = Engine.KickLowestStats(confirmed)
			if G.Notify then
				G.Notify("Kick Lowest Stats", msg, ok and "warn" or "err")
			end
		end, C.ObjL)

		local fLag = UI.monTab.Folder("Server Health & Reset (—)", true, true)
		local lagLbl = fLag:Label("Ping: — · PhysFPS: — · Up: —", C.Mut)
		local autoLbl = fLag:Label("Auto-Reset: Lag OFF · Uptime OFF", C.Mut)
		local rejoinLbl = fLag:Label("Rejoin: OFF", C.Mut)

		local function defaultResetLabel()
			if mcfg.autoLeaveOnReset then
				return "Kick All & Reset Server"
			end
			return "Kick Everyone (No Leave)"
		end

		local resetBtn
		local resetArmed = false
		local resetToken = 0
		resetBtn = fLag:Button(defaultResetLabel(), function()
			if not resetArmed then
				resetArmed = true
				resetToken = resetToken + 1
				local myToken = resetToken
				resetBtn.SetText("Tap Again to Confirm")
				resetBtn.SetColor(C.Gold, Color3.fromRGB(16, 20, 28))
				if G.Notify then
					G.Notify("Confirm Server Reset", "Tap again within 5s to kick everyone.", "warn")
				end
				Env.tDelay(5, function()
					if resetArmed and resetToken == myToken then
						resetArmed = false
						resetBtn.SetText(defaultResetLabel())
						resetBtn.SetColor(C.Red, Color3.new(1, 1, 1))
					end
				end)
				return
			end
			resetArmed = false
			resetToken = resetToken + 1
			resetBtn.SetText(defaultResetLabel())
			resetBtn.SetColor(C.Red, Color3.new(1, 1, 1))
			local ok, msg = Lag.ResetServer()
			if G.Notify then
				G.Notify("Server Reset", msg, ok and "warn" or "err")
			end
		end, C.Red)

		fLag:Button("Join Private Server", function()
			local Rejoin = G.Monitor and G.Monitor.Rejoin
			if Rejoin and type(Rejoin.JoinPrivateServer) == "function" then
				Rejoin.JoinPrivateServer()
			elseif G.Notify then
				G.Notify("Private Server", "Rejoin module unavailable.", "err")
			end
		end, C.Sky)

		UI.SyncMonitorLabels = function()
			if manualBtn then
				manualBtn.SetText(mcfg.useKick and "Kick Player" or "Ban Player")
			end
			if resetBtn and not resetArmed then
				resetBtn.SetText(defaultResetLabel())
			end
		end

		local function refreshPlayers()
			clearContainer(playerBox)
			local list = Players:GetPlayers()
			local otherCount = 0
			local now = os.clock()
			local grace = mcfg.gracePeriod or 20
			local scanTimeout = mcfg.scanTimeout or 100
			local minLvl = mcfg.minimumLevel or 17
			local reqPct = (mcfg.requiredPercent or 0.80) * 100
			local minBees = mcfg.minBeesRequired or 45

			for i = 1, #list do
				local p = list[i]
				if p ~= LP then
					otherCount = otherCount + 1
					local pName = p.Name
					local hiveData = MonState.LastScanResults[pName]
					local checkedData = MonState.CheckedPlayers[pName]
					local isWl = G.IsWhitelisted(pName)
					local jt = MonState.PlayerJoinTimes[pName]
					local inGrace = jt and ((now - jt) < grace)

					local bg = C.Fld
					local ac = C.Mut
					local txtCol = C.Txt
					local statTxt = "..."
					local statCol = C.Mut

					if isWl then
						bg = C.SkyBg
						ac = C.Sky
						txtCol = C.Sky
						statCol = C.Sky
						if hiveData then
							statTxt = string.format("LVL %.1f · WL", hiveData.avgLevel or 0)
						else
							statTxt = "whitelisted"
						end
					elseif inGrace then
						local rem = math.max(0, math.ceil(grace - (now - jt)))
						bg = C.GoldBg
						ac = C.Gold
						statCol = C.Gold
						statTxt = string.format("⏳ %ds", rem)
					elseif hiveData then
						local avg = hiveData.avgLevel or 0
						local total = hiveData.totalBees or 0
						local pct = 0
						if checkedData and checkedData.details and checkedData.details.percentAtLevel then
							pct = checkedData.details.percentAtLevel * 100
						elseif total > 0 then
							local okCount = 0
							for lvl, cnt in pairs(hiveData.levelCounts or {}) do
								if lvl >= minLvl then
									okCount = okCount + cnt
								end
							end
							pct = (okCount / total) * 100
						end
						statTxt = string.format("LVL %.1f · %.0f%%", avg, pct)
						if total < minBees then
							bg = C.GoldBg
							ac = C.Gold
							statCol = C.Gold
						elseif pct >= reqPct then
							bg = C.GrnBg
							ac = C.Grn
							statCol = C.Grn
						else
							bg = C.RedBg
							ac = C.Red
							statCol = C.Red
						end
					else
						local rem = 0
						if jt then
							rem = math.max(0, math.ceil((grace + scanTimeout) - (now - jt)))
						end
						bg = C.SkyBg
						ac = C.Sky
						statCol = C.Sky
						statTxt = string.format("SCAN (%ds)", rem)
					end

					local row = makeRow(playerBox, bg, ac, 24)
					Th.txt(row, pName, 11, txtCol, Enum.Font.GothamMedium, {
						Position = UDim2.fromOffset(8, 0),
						Size = UDim2.new(0.54, -8, 1, 0),
						TextTruncate = Enum.TextTruncate.AtEnd,
					})
					Th.txt(row, statTxt, 10, statCol, Enum.Font.GothamBold, {
						Position = UDim2.new(0.54, 0, 0, 0),
						Size = UDim2.new(0.46, -6, 1, 0),
						TextXAlignment = Enum.TextXAlignment.Right,
					})

					if not isWl then
						local hit = Th.mk("TextButton", {
							BackgroundTransparency = 1,
							Text = "",
							Size = UDim2.fromScale(1, 1),
						}, row)
						hit.Activated:Connect(function()
							manualIn.Set(pName)
							if G.Notify then
								G.Notify("Monitor", "Selected " .. pName, "info")
							end
						end)
					end
				end
			end

			if otherCount == 0 then
				Th.txt(playerBox, "No other players in server", 11, C.Mut, Enum.Font.Gotham, {
					Size = UDim2.new(1, 0, 0, 20),
					TextXAlignment = Enum.TextXAlignment.Center,
				})
			end
		end

		local function refreshBanned()
			clearContainer(bannedBox)
			local count = 0
			for name, data in pairs(MonState.BannedPlayers) do
				count = count + 1
				local bg = C.GoldBg
				local ac = C.Gold
				local badge = "..."
				if data.dryRun then
					bg = C.GoldBg
					ac = C.Gold
					badge = "!"
				elseif data.verified then
					bg = C.GrnBg
					ac = C.Grn
					badge = "OK"
				elseif data.failed then
					bg = C.RedBg
					ac = C.Red
					badge = "F"
				end
				local row = makeRow(bannedBox, bg, ac, 22)
				local labelTxt = name .. (data.escalated and " [BAN]" or "")
				Th.txt(row, labelTxt, 10.5, ac, Enum.Font.GothamMedium, {
					Position = UDim2.fromOffset(8, 0),
					Size = UDim2.new(1, -34, 1, 0),
					TextTruncate = Enum.TextTruncate.AtEnd,
				})
				Th.txt(row, badge, 9.5, ac, Enum.Font.GothamBold, {
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -6, 0, 0),
					Size = UDim2.fromOffset(22, 22),
					TextXAlignment = Enum.TextXAlignment.Center,
				})
			end

			if count == 0 then
				Th.txt(bannedBox, "None", 11, C.Mut, Enum.Font.Gotham, {
					Size = UDim2.new(1, 0, 0, 18),
					TextXAlignment = Enum.TextXAlignment.Center,
				})
			end
		end

		local updating = false
		UI.UpdateMonitor = function()
			if updating or not G.State.alive then
				return
			end
			updating = true
			pcall(function()
				local total = #Players:GetPlayers()
				local maxP = mcfg.maxPlayers or 6
				fPlayers:SetTitle(string.format("Live Players (%d/%d)", total, maxP))

				local running = MonState.IsRunning
				local modeTxt = mcfg.dryRun and "DRY RUN" or (mcfg.useKick and "/kick" or "/ban")
				if running then
					statusLbl.Set(string.format("ACTIVE · %s", modeTxt), mcfg.dryRun and C.Gold or C.Grn)
					toggleBtn.SetText("Stop Monitor")
					toggleBtn.SetColor(C.Red, Color3.new(1, 1, 1))
					if win.SetPill then
						win.SetPill(string.format("Sync · MON %d/%d", total, maxP), mcfg.dryRun and C.Gold or C.Grn)
					end
				else
					statusLbl.Set(string.format("PAUSED · %s", modeTxt), C.Mut)
					toggleBtn.SetText("Start Monitor")
					toggleBtn.SetColor(C.Grn, Color3.fromRGB(16, 20, 28))
					if win.SetPill then
						win.SetPill("BSS Sync", C.Sky)
					end
				end

				refreshPlayers()
				refreshBanned()

				if Lag then
					local snap = Lag.GetSnapshot()
					fLag:SetTitle(string.format("Server Health & Reset (%dms)", snap.pingMs))
					local lagCol = C.Mut
					if snap.isLagging then
						lagCol = C.Red
					elseif snap.pingMs >= ((mcfg.lagPingThreshold or 500) * 0.75) then
						lagCol = C.Gold
					end
					local extra = snap.isResetting and " · RESETTING" or (snap.isLagging and (" · LAG " .. tostring(snap.sustainedSec) .. "s") or "")
					lagLbl.Set(string.format("Ping: %dms · PhysFPS: %d · Up: %s%s", snap.pingMs, snap.physFps, snap.uptimeStr, extra), lagCol)
					local lagFlag = snap.autoResetOnLag and "ON" or "OFF"
					local upFlag = (snap.maxUptimeResetHours and snap.maxUptimeResetHours > 0) and (tostring(snap.maxUptimeResetHours) .. "h") or "OFF"
					autoLbl.Set(string.format("Auto-Reset: Lag %s · Uptime %s", lagFlag, upFlag), (snap.autoResetOnLag or (snap.maxUptimeResetHours and snap.maxUptimeResetHours > 0)) and C.Sky or C.Mut)
				end

				if G.Monitor and G.Monitor.Rejoin and type(G.Monitor.Rejoin.GetStatusLabel) == "function" then
					local rTxt = G.Monitor.Rejoin.GetStatusLabel()
					local rCol = mcfg.autoRejoin and C.Grn or C.Mut
					if G.Monitor.Rejoin.IsRejoining then
						rCol = C.Gold
					end
					rejoinLbl.Set(rTxt, rCol)
				end
			end)
			updating = false
		end

		UI.UpdateMonitor()
	end

	G.UI.MonitorTab = MonitorTab
	return MonitorTab
end

-- >>> module: ui/webhooks_tab.lua
_G.BlueHiveSync._mods["ui/webhooks_tab"] = function()
	-- ui/webhooks_tab.lua — Unified Discord webhooks tab (StatMonitor Graph + VIP Monitor & Lag).
	local G = _G.BlueHiveSync
	local U = G.Util
	local cfg = G.Config
	local UID = G.Account.UID
	local C = G.Theme.C
	local ICO = G.Theme.ICO
	local Net = G.Network

	local WebhooksTab = {}

	function WebhooksTab.build(win)
		local UI = G.UI
		local mcfg = cfg.monitor
		local Hook = G.Monitor.Webhook
		local Lag = G.Monitor.Lag

		UI.hookTab = win.mkTab("Webhooks", ICO.Hook)

		-- ── Left Column: StatMonitor Graph Webhook ───────────────────────────
		local fSm = UI.hookTab.Folder("StatMonitor Graph", false, true)
		fSm:Switch("Send Graph to Discord", cfg.sendDiscord, function(v)
			cfg.sendDiscord = v
			G.SaveConfig()
		end, "Posts StatMonitor PNG to your Discord webhook on each hourly sync.")
		UI.hookIn = fSm:TextBox("StatMonitor Webhook URL", G.GetWebhook(), function(v)
			if v ~= "" and not string.match(v, "^https?://") then
				if G.Notify then
					G.Notify("Webhook URL", "URL must start with https://", "err")
				end
				return
			end
			cfg.webhooks[UID] = v
			G.SaveConfig()
		end, true)
		UI.testBtn = fSm:Button("Send Test Graph", function()
			Net.doTest()
		end, C.Acc)
		UI.hStat = fSm:Label("Optional: saves locally per account on this device.", C.Mut)

		-- ── Right Column: VIP Monitor & Lag Webhook ──────────────────────────
		local fMn = UI.hookTab.Folder("VIP Monitor & Lag", true, true)
		fMn:Switch("Monitor Alerts", mcfg.webhookEnabled, function(v)
			mcfg.webhookEnabled = v
			G.SaveConfig()
		end, "Sends join/leave/kick and lag alerts to the Monitor webhook below.")

		local monHookIn = fMn:TextBox("Monitor Webhook URL", mcfg.webhookUrl, function(v)
			if v ~= "" and not string.match(v, "^https?://") then
				if G.Notify then
					G.Notify("Webhook URL", "URL must start with https://", "err")
				end
				return
			end
			mcfg.webhookUrl = v
			G.SaveConfig()
		end, true)

		local uidIn = fMn:TextBox("Discord User ID (@mention)", mcfg.discordUserId, function(v)
			if v ~= "" and not string.match(v, "^%d+$") then
				if G.Notify then
					G.Notify("Discord User ID", "Use numbers only for @mentions.", "err")
				end
				return
			end
			mcfg.discordUserId = v
			G.SaveConfig()
		end, false)

		fMn:Button("Send Test Alert", function()
			mcfg.webhookUrl = U.trim(monHookIn.Get())
			mcfg.discordUserId = U.trim(uidIn.Get())
			G.SaveConfig()
			local ok, msg = Hook.SendTestNotification()
			if G.Notify then
				G.Notify("Monitor Webhook", msg, ok and "ok" or "err")
			end
		end, C.Acc)

		fMn:Button("Test Lag Alert (3x)", function()
			mcfg.webhookUrl = U.trim(monHookIn.Get())
			mcfg.discordUserId = U.trim(uidIn.Get())
			G.SaveConfig()
			local ok, msg = Lag.SendTestAlert()
			if G.Notify then
				G.Notify("Lag Alert Test", msg, ok and "ok" or "err")
			end
		end, C.ObjL)
	end

	G.UI.WebhooksTab = WebhooksTab
	return WebhooksTab
end

-- >>> module: ui/config_tab.lua
_G.BlueHiveSync._mods["ui/config_tab"] = function()
	-- ui/config_tab.lua — Unified Config tab (API Key, Sync/UI toggles, Whitelist, Monitor & Lag rules).
	local G = _G.BlueHiveSync
	local U = G.Util
	local ST = G.State
	local cfg = G.Config
	local UID = G.Account.UID
	local Th = G.Theme
	local C = Th.C
	local ICO = Th.ICO
	local Net = G.Network

	local ConfigTab = {}

	local function clearContainer(box)
		if not box then
			return
		end
		local kids = box:GetChildren()
		for i = 1, #kids do
			local ch = kids[i]
			if ch:IsA("Frame") or ch:IsA("TextLabel") or ch:IsA("TextButton") then
				ch:Destroy()
			end
		end
	end

	local function makeRow(parent, bg, accent, height)
		local row = Th.mk("Frame", {
			BackgroundColor3 = bg,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Size = UDim2.new(1, 0, 0, height or 22),
		}, parent)
		Th.cr(row, 4)
		Th.mk("Frame", {
			BackgroundColor3 = accent,
			BorderSizePixel = 0,
			Size = UDim2.new(0, 3, 1, 0),
		}, row)
		return row
	end

	function ConfigTab.build(win)
		local UI = G.UI
		local mcfg = cfg.monitor
		local needSet = (U.trim(cfg.url) == "" or G.GetKey() == "")

		UI.cfgTab = win.mkTab("Config", ICO.Set)
		UI.setTab = UI.cfgTab

		-- ── Left Column: Connection, Sync/UI Toggles, Whitelist ──────────────
		local fCn = UI.cfgTab.Folder("Dashboard Connection", false, true)
		UI.keyIn = fCn:TextBox("API Key (from Blue Hive)", G.GetKey(), function(v)
			local prev = G.GetKey()
			local clean = U.trim(v)
			cfg.apiKey = clean
			cfg.keys[UID] = clean
			G.SaveConfig()
			if clean ~= "" and clean ~= prev then
				if UI.stat then
					UI.stat.Set("API Key saved — click Send Hive Snapshot", C.Grn)
				end
				if UI.setupStat then
					UI.setupStat.Set("API Key saved — click Save & Sync Hive", C.Grn)
				end
				if G.Notify then
					G.Notify("API Key Saved", "Click Save & Sync Hive to link this account.", "ok")
				end
			end
		end, true)
		UI.connectBtn = fCn:Button("Save & Sync Hive", function()
			Net.doSync("manual")
		end, C.Gold)
		UI.setupStat = fCn:Label(needSet and "Paste your API Key above to connect." or "API Key saved — ready to sync.", needSet and C.Gold or C.Mut)

		local fSu = UI.cfgTab.Folder("Sync & UI", false, true)
		fSu:Switch("Auto Hourly Sync (1h)", cfg.autoEnabled, function(v)
			cfg.autoEnabled = v
			if v and ST.nextAt <= os.time() then
				ST.nextAt = os.time() + G.Const.SYNC_SEC
			end
			G.SaveConfig()
			pcall(G.SaveRuntimeState)
		end, "Sends hourly StatMonitor graph every 60m + hive snapshot every 4h or on change.")
		fSu:Switch("Record Hourly Graphs", cfg.recordGraphs, function(v)
			cfg.recordGraphs = v
			G.SaveConfig()
		end, "Samples honey, backpack %, 28 buffs & planters locally (read-only).")
		fSu:Switch("Show Mobile Toggle", cfg.showMobileToggle, function(v)
			cfg.showMobileToggle = v
			if win.MobileBtn then
				win.MobileBtn.Visible = v
			end
			G.SaveConfig()
		end, "Shows draggable floating toggle for Delta/mobile.")

		local fWl = UI.cfgTab.Folder("Whitelist", false, false)
		local wlIn = fWl:TextBox("Username", "", nil, false)
		local wlBox
		local function rebuildWhitelist()
			clearContainer(wlBox)
			local wl = mcfg.whitelist or {}
			if #wl == 0 then
				Th.txt(wlBox, "No whitelisted usernames.", 11, C.Mut, Enum.Font.Gotham, {
					Size = UDim2.new(1, 0, 0, 18),
					TextXAlignment = Enum.TextXAlignment.Center,
				})
				return
			end
			for i = 1, #wl do
				local name = wl[i]
				local row = makeRow(wlBox, C.SkyBg, C.Sky, 22)
				Th.txt(row, name, 11, C.Txt, Enum.Font.GothamMedium, {
					Position = UDim2.fromOffset(8, 0),
					Size = UDim2.new(1, -34, 1, 0),
					TextTruncate = Enum.TextTruncate.AtEnd,
				})
				local rm = Th.mk("TextButton", {
					AutoButtonColor = false,
					BackgroundColor3 = C.Red,
					BorderSizePixel = 0,
					Font = Enum.Font.GothamBold,
					Text = "x",
					TextColor3 = Color3.new(1, 1, 1),
					TextSize = 11,
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -4, 0.5, 0),
					Size = UDim2.fromOffset(18, 16),
				}, row)
				Th.cr(rm, 3)
				rm.Activated:Connect(function()
					G.RemoveFromWhitelist(name)
					rebuildWhitelist()
					if UI.UpdateMonitor then
						UI.UpdateMonitor()
					end
				end)
			end
		end

		fWl:Button("Add to Whitelist", function()
			local name = wlIn.Get()
			if G.AddToWhitelist(name) then
				wlIn.Set("")
				rebuildWhitelist()
				if UI.UpdateMonitor then
					UI.UpdateMonitor()
				end
				if G.Notify then
					G.Notify("Whitelist", "Added " .. name, "ok")
				end
			elseif G.Notify then
				G.Notify("Whitelist", "Enter a new username.", "warn")
			end
		end, C.Grn)
		wlBox = fWl:Container()
		rebuildWhitelist()

		-- ── Right Column: Monitor Rules, Lag Settings & Platform ─────────────
		local fRules = UI.cfgTab.Folder("Monitor Rules", true, false)
		fRules:Switch("Auto-Start on Load", mcfg.autoStart, function(v)
			mcfg.autoStart = v
			G.SaveConfig()
		end, "Starts monitoring automatically when HiveMind loads.")
		fRules:Switch("Dry Run (Log Only)", mcfg.dryRun, function(v)
			mcfg.dryRun = v
			G.SaveConfig()
			if UI.UpdateMonitor then
				UI.UpdateMonitor()
			end
		end, "Logs violations without sending /kick or /ban commands.")
		fRules:Switch("Use /kick (off = /ban)", mcfg.useKick, function(v)
			mcfg.useKick = v
			G.SaveConfig()
			if UI.SyncMonitorLabels then
				UI.SyncMonitorLabels()
			end
			if UI.UpdateMonitor then
				UI.UpdateMonitor()
			end
		end, "Switches between /kick and /ban chat commands.")
		fRules:Switch("Ban on Rejoin", mcfg.banOnRejoin, function(v)
			mcfg.banOnRejoin = v
			G.SaveConfig()
		end, "Automatically /ban players who rejoin after being kicked.")

		fRules:NumberInput("Min Bee Level", mcfg.minimumLevel, 1, 23, false, function(n)
			mcfg.minimumLevel = n
			G.SaveConfig()
			if UI.UpdateMonitor then UI.UpdateMonitor() end
		end)
		fRules:NumberInput("Required %", math.floor((mcfg.requiredPercent or 0.80) * 100 + 0.5), 0, 100, false, function(n)
			mcfg.requiredPercent = n / 100
			G.SaveConfig()
			if UI.UpdateMonitor then UI.UpdateMonitor() end
		end)
		fRules:NumberInput("Min Bees", mcfg.minBeesRequired, 1, 50, false, function(n)
			mcfg.minBeesRequired = n
			G.SaveConfig()
			if UI.UpdateMonitor then UI.UpdateMonitor() end
		end)
		fRules:NumberInput("Max Players", mcfg.maxPlayers, 1, 6, false, function(n)
			mcfg.maxPlayers = n
			G.SaveConfig()
			if UI.UpdateMonitor then UI.UpdateMonitor() end
		end)
		fRules:NumberInput("Scan Interval (s)", mcfg.checkInterval, 1, 300, false, function(n)
			mcfg.checkInterval = n
			G.SaveConfig()
		end)
		fRules:NumberInput("Grace Period (s)", mcfg.gracePeriod, 0, 120, false, function(n)
			mcfg.gracePeriod = n
			G.SaveConfig()
			if UI.UpdateMonitor then UI.UpdateMonitor() end
		end)
		fRules:NumberInput("Scan Timeout (s)", mcfg.scanTimeout, 1, 300, false, function(n)
			mcfg.scanTimeout = n
			G.SaveConfig()
			if UI.UpdateMonitor then UI.UpdateMonitor() end
		end)
		fRules:NumberInput("Ban Cooldown (s)", mcfg.banCooldown, 1, 60, false, function(n)
			mcfg.banCooldown = n
			G.SaveConfig()
		end)
		fRules:NumberInput("Alert Re-Notify (s)", mcfg.mobileRenotifyInterval, 60, 3600, false, function(n)
			mcfg.mobileRenotifyInterval = n
			G.SaveConfig()
		end)

		local fLagCfg = UI.cfgTab.Folder("Lag & Reset Settings", true, false)
		fLagCfg:Switch("Lag Detector (3x Ping)", mcfg.lagDetectEnabled, function(v)
			mcfg.lagDetectEnabled = v
			G.SaveConfig()
			if UI.UpdateMonitor then UI.UpdateMonitor() end
		end, "Pings Discord 3 separate times when server lag stays above threshold.")
		fLagCfg:NumberInput("Max Ping (ms)", mcfg.lagPingThreshold, 100, 5000, false, function(n)
			mcfg.lagPingThreshold = n
			G.SaveConfig()
		end)
		fLagCfg:NumberInput("Min PhysFPS (0=off)", mcfg.lagFpsThreshold, 0, 55, false, function(n)
			mcfg.lagFpsThreshold = n
			G.SaveConfig()
		end)
		fLagCfg:NumberInput("Sustained Lag (s)", mcfg.lagDuration, 5, 120, false, function(n)
			mcfg.lagDuration = n
			G.SaveConfig()
		end)
		fLagCfg:NumberInput("Alert Cooldown (s)", mcfg.lagCooldown, 60, 3600, false, function(n)
			mcfg.lagCooldown = n
			G.SaveConfig()
		end)
		fLagCfg:Switch("Auto-Leave After Kick All", mcfg.autoLeaveOnReset, function(v)
			mcfg.autoLeaveOnReset = v
			G.SaveConfig()
			if UI.SyncMonitorLabels then
				UI.SyncMonitorLabels()
			end
		end, "Disconnects your client after kicking everyone so Roblox resets the VIP server.")
		fLagCfg:Switch("Announce Reset in Chat", mcfg.announceResetInChat, function(v)
			mcfg.announceResetInChat = v
			G.SaveConfig()
		end, "Warns players in chat before kicking everyone to reset the server.")
		fLagCfg:Switch("Auto-Reset on Sustained Lag", mcfg.autoResetOnLag, function(v)
			mcfg.autoResetOnLag = v
			G.SaveConfig()
			if UI.UpdateMonitor then
				UI.UpdateMonitor()
			end
		end, "Automatically runs Kick All & Reset 2s after the 3x lag alert burst.")
		fLagCfg:NumberInput("Max Uptime Reset (h, 0=off)", mcfg.maxUptimeResetHours, 0, 48, false, function(n)
			mcfg.maxUptimeResetHours = n
			G.SaveConfig()
			if UI.UpdateMonitor then
				UI.UpdateMonitor()
			end
		end)
		fLagCfg:TextBox("VIP Server ID (1-Tap Link)", mcfg.vipServerId, function(v)
			if v ~= "" and not string.match(v, "^%d+$") then
				if G.Notify then
					G.Notify("VIP Server ID", "Enter numbers only from the Configure URL.", "err")
				end
				return
			end
			mcfg.vipServerId = v
			G.SaveConfig()
		end, false)

		local fRejoin = UI.cfgTab.Folder("Auto Rejoin & Private Server", true, false)
		fRejoin:Switch("Auto Rejoin on Disconnect", mcfg.autoRejoin, function(v)
			mcfg.autoRejoin = v
			G.SaveConfig()
			if UI.UpdateMonitor then
				UI.UpdateMonitor()
			end
		end, "Automatically rejoins after disconnects using your private server link (or same server).")
		fRejoin:Switch("Public Server Fallback", mcfg.autoRejoinPublicFallback, function(v)
			mcfg.autoRejoinPublicFallback = v
			G.SaveConfig()
		end, "If OFF (recommended for VIP hosts), never joins a random public server.")

		local vipLinkIn = fRejoin:TextBox("Private Server Link", mcfg.privateServerLink, function(v)
			local Rejoin = G.Monitor and G.Monitor.Rejoin
			if Rejoin and type(Rejoin.ValidateLink) == "function" then
				local ok = Rejoin.ValidateLink(v, true)
				if not ok then
					return
				end
			end
			mcfg.privateServerLink = U.trim(v)
			G.SaveConfig()
			if UI.UpdateMonitor then
				UI.UpdateMonitor()
			end
		end, true)

		fRejoin:Button("Join Private Server", function()
			local Rejoin = G.Monitor and G.Monitor.Rejoin
			if not Rejoin then
				return
			end
			local curLink = U.trim(vipLinkIn.Get())
			if curLink ~= "" then
				local okVal = Rejoin.ValidateLink(curLink, true)
				if not okVal then
					return
				end
				mcfg.privateServerLink = curLink
				G.SaveConfig()
			end
			Rejoin.JoinPrivateServer()
		end, C.Sky)

		fRejoin:Switch("Queue HiveMind on Teleport", mcfg.autoRejoinQueueLoader, function(v)
			mcfg.autoRejoinQueueLoader = v
			G.SaveConfig()
		end, "Reloads HiveMind and the recovery watcher automatically after teleporting.")
		fRejoin:Switch("Auto-Rejoin After Lag Reset", mcfg.autoRejoinAfterReset, function(v)
			mcfg.autoRejoinAfterReset = v
			G.SaveConfig()
		end, "Waits after Kick All & Reset Server, then joins the fresh VIP instance.")
		fRejoin:NumberInput("Reset Wait (s)", mcfg.autoRejoinResetDelaySec, 5, 60, false, function(n)
			mcfg.autoRejoinResetDelaySec = n
			G.SaveConfig()
		end)
		fRejoin:Switch("Alt Follow VIP Reset", mcfg.altFollowReset, function(v)
			mcfg.altFollowReset = v
			G.SaveConfig()
		end, "Detects the host reset chat notice and rejoins behind Main after a delay.")
		fRejoin:NumberInput("Alt Wait (s)", mcfg.altFollowResetDelaySec, 5, 90, false, function(n)
			mcfg.altFollowResetDelaySec = n
			G.SaveConfig()
		end)
		fRejoin:Switch("Pause on Err 273 (Same Acct)", mcfg.autoRejoinSkipSameAccount, function(v)
			mcfg.autoRejoinSkipSameAccount = v
			G.SaveConfig()
		end, "Prevents kick loops when logging into the same account on another device.")
		fRejoin:Switch("Resume Monitor After Rejoin", mcfg.autoResumeMonitor, function(v)
			mcfg.autoResumeMonitor = v
			G.SaveConfig()
		end, "Restarts VIP Monitor automatically if it was active before rejoining.")
		fRejoin:Switch("Discord Disconnect Alerts", mcfg.autoRejoinNotifyWebhook, function(v)
			mcfg.autoRejoinNotifyWebhook = v
			G.SaveConfig()
		end, "Sends disconnect & rejoin summary embeds to your Monitor webhook.")
		fRejoin:Switch("Soft-Freeze Watchdog", mcfg.freezeWatchdogEnabled, function(v)
			mcfg.freezeWatchdogEnabled = v
			G.SaveConfig()
		end, "Triggers rejoin if server time freezes silently with no error popup.")
		fRejoin:NumberInput("Freeze Timeout (s)", mcfg.freezeWatchdogSec, 30, 300, false, function(n)
			mcfg.freezeWatchdogSec = n
			G.SaveConfig()
		end)
		fRejoin:Switch("Safe Mobile Anti-Lag", mcfg.safeAntiLag, function(v)
			mcfg.safeAntiLag = v
			G.SaveConfig()
			if G.Monitor and G.Monitor.AntiLag then
				G.Monitor.AntiLag.Apply(v)
			end
		end, "Lowers graphics quality, disables shadows & water waves (reversible, zero hooks).")
	end

	G.UI.ConfigTab = ConfigTab
	return ConfigTab
end

-- >>> module: ui/logs_tab.lua
_G.BlueHiveSync._mods["ui/logs_tab"] = function()
	-- ui/logs_tab.lua — Unified Logs & Dev Diagnostics tab (Sync + Monitor logs + dev tools).
	local G = _G.BlueHiveSync
	local LP = G.Account.LP
	local UID = G.Account.UID
	local U = G.Util
	local Env = G.Env
	local Th = G.Theme
	local C = Th.C
	local ICO = Th.ICO
	local Net = G.Network
	local Tele = G.Telemetry

	local LogsTab = {}

	local function clearContainer(box)
		if not box then
			return
		end
		local kids = box:GetChildren()
		for i = 1, #kids do
			local ch = kids[i]
			if ch:IsA("Frame") or ch:IsA("TextLabel") or ch:IsA("TextButton") then
				ch:Destroy()
			end
		end
	end

	function LogsTab.build(win)
		local UI = G.UI
		local mcfg = G.Config.monitor
		local Logger = G.Monitor.Logger
		local Chat = G.Monitor.Chat

		UI.logsTab = win.mkTab("Logs", ICO.Log)

		-- ── Left Column: Unified Activity Logs ───────────────────────────────
		local fLogs = UI.logsTab.Folder("Activity Logs", false, true)
		fLogs:CycleButton("Log Level", {
			{ display = "DEBUG", value = "DEBUG" },
			{ display = "INFO", value = "INFO" },
			{ display = "WARN", value = "WARN" },
			{ display = "ERROR", value = "ERROR" },
			{ display = "CRITICAL", value = "CRITICAL" },
			{ display = "NONE", value = "NONE" },
		}, mcfg.logLevel, function(v)
			mcfg.logLevel = v
			Logger.SetLevel(v)
			G.SaveConfig()
		end)
		fLogs:Button("Clear Logs", function()
			Logger.Clear()
			if UI.UpdateLogs then
				UI.UpdateLogs()
			end
		end, C.Obj)
		local logBox = fLogs:Container()

		-- ── Right Column: Dev & Diagnostics ──────────────────────────────────
		local fDev = UI.logsTab.Folder("Dev & Diagnostics", true, true)
		local dVer = fDev:Label(string.format("v%s · %s (%s)", tostring(G.Const.VERSION), LP.Name, tostring(UID)), C.Txt)
		local _, initChat = Chat.IsAvailable()
		local dEnv = fDev:Label(string.format("%s · %s", U.exec(), tostring(initChat)), C.Mut)
		local dBuf = fDev:Label("Buffer: 0m · Next: --:--:--", C.Sky)

		fDev:Button("Save Local Hive .json", function()
			Net.doLocal()
		end, C.ObjL)
		fDev:Button("Reset Hour Buffer", function()
			Tele.resetBuf(false)
			if G.Notify then
				G.Notify("Hour Buffer Reset", "Started a fresh 60m window.", "info")
			end
			if UI.UpdateLabels then
				pcall(UI.UpdateLabels)
			end
		end, C.Obj)
		fDev:Button("Test Chat", function()
			local ok, msg = Chat.SendTestMessage()
			if G.Notify then
				G.Notify("Monitor Chat", ok and ("Sent via " .. tostring(msg)) or tostring(msg), ok and "ok" or "err")
			end
		end, C.ObjL)

		UI.UpdateLogs = function()
			clearContainer(logBox)
			local entries = Logger.GetRecent(14)
			if #entries == 0 then
				Th.txt(logBox, "No log entries yet.", 10.5, C.Mut, Enum.Font.Gotham, {
					Size = UDim2.new(1, 0, 0, 18),
					TextXAlignment = Enum.TextXAlignment.Center,
				})
				return
			end
			for i = 1, #entries do
				local e = entries[i]
				local col = C.Mut
				if e.level >= 4 then
					col = C.Red
				elseif e.level == 3 then
					col = C.Gold
				elseif e.type == "Sync" then
					col = C.Sky
				elseif e.type == "Pass" or e.type == "Start" or e.type == "BanVerified" then
					col = C.Grn
				end
				Th.txt(logBox, string.format("[%s] %s", e.time, e.message), 10, col, Enum.Font.Gotham, {
					AutomaticSize = Enum.AutomaticSize.Y,
					TextWrapped = true,
					Size = UDim2.new(1, 0, 0, 0),
				})
			end
		end

		UI.UpdateDevInfo = function()
			pcall(function()
				dVer.Set(string.format("v%s · %s (%s)", tostring(G.Const.VERSION), LP.Name, tostring(UID)))
				local _, chatMode = Chat.IsAvailable()
				dEnv.Set(string.format("%s · %s", U.exec(), tostring(chatMode)))
				local tm = 0
				if G.Buffer and G.Buffer.windowStart then
					tm = math.floor(math.max(0, os.time() - G.Buffer.windowStart) / 60)
				end
				local nextStr = G.Config.autoEnabled and U.cd(G.State.nextAt - os.time()) or "Paused"
				dBuf.Set(string.format("Buffer: %dm · Next: %s", tm, nextStr))
			end)
		end

		Logger.OnLog(function()
			Env.tSpawn(function()
				if UI.UpdateLogs and G.State.alive then
					pcall(UI.UpdateLogs)
				end
			end)
		end)

		UI.UpdateLogs()
		UI.UpdateDevInfo()
	end

	G.UI.LogsTab = LogsTab
	return LogsTab
end

-- >>> module: init.lua
_G.BlueHiveSync._mods["init"] = function()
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
end

_G.BlueHiveSync.Require("init")
